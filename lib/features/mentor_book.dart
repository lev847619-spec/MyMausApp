import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/transfer.dart';
import '../protocol.dart';
import '../ui_common.dart';
import '../workspace.dart';
import 'mentor_models.dart';

typedef MentorCall =
    Future<Json> Function(
      String method,
      String path, {
      Json? body,
      Map<String, String>? query,
      Duration timeout,
    });

typedef MentorFileDownloader =
    Future<FileDownload> Function(
      String departmentId,
      DepartmentOutputFile file, {
      void Function(double? share)? onProgress,
    });

/// State and API bridge for Mentor 6.5 (Zero-Effort Philosophy).
///
/// Mirrors the server endpoints on `openmausbot-local`:
/// - `GET /api/mentor/supervisor/overview`
/// - `GET /api/mentor/supervisor/memory`
/// - `POST /api/mentor/supervisor/diagnose`
/// - `POST /api/mentor/supervisor/confirm-action`
/// - `POST /api/mentor/supervisor/chat`
/// - `POST /api/mentor/supervisor/incidents/:id/fix`
/// - `GET /api/mentor/departments`
/// - `GET /api/mentor/departments/:id/projects`
/// - `POST /api/mentor/departments/:id/projects/run`
/// - `GET /api/mentor/departments/:id/outputs/:filename`
class MentorBook extends ChangeNotifier {
  MentorBook(
    this.store, {
    MentorCall? call,
    MentorFileDownloader? downloadFile,
    this.enablePolling = true,
  }) : _call = call,
       _downloadFile = downloadFile {
    _api = store.api;
    _online = store.connected;
    store.addListener(_watch);
    unawaited(_loadPreferences());
  }

  static const _clientModeKey = 'mymaus.mentor.clientMode';
  static const _maxOutputBytes = 250 * 1024 * 1024;

  final Workspace store;
  final MentorCall? _call;
  final MentorFileDownloader? _downloadFile;
  final bool enablePolling;

  MausApi? _api;
  bool _online = false;
  bool _disposed = false;
  int _generation = 0;
  Timer? _pollTimer;

  /// Calm Client Mode is enabled by default.
  bool clientMode = true;
  bool loading = true;
  bool loaded = false;
  bool unavailable = false;
  String? error;

  MentorOverview? overview;
  MentorMemorySummary? memory;
  List<MentorDepartmentSummary> departments = [];

  bool diagnosing = false;
  MentorDiagnosticReport? lastDiagnostic;
  MentorPendingAction? activePendingAction;
  bool confirmingAction = false;
  String? actionResultMessage;
  bool actionResultOk = true;

  bool sendingChat = false;
  MentorSupervisorMessage? lastChatReply;

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      final saved = prefs.getBool(_clientModeKey);
      if (!_disposed && saved != null && saved != clientMode) {
        clientMode = saved;
        _changed();
      }
    } catch (_) {
      // Plain widget tests or unavailable storage keep default Client Mode.
    }
  }

  Future<void> setClientMode(bool value) async {
    if (clientMode == value) return;
    clientMode = value;
    _changed();
    if (!value && memory == null) {
      unawaited(refreshMemory());
    }
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      await prefs.setBool(_clientModeKey, value);
    } catch (_) {
      // Ignore preference storage errors in tests.
    }
  }

  Future<void> toggleDetails() => setClientMode(!clientMode);

  Future<Json> send(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 25),
  }) {
    if (_call case final call?) {
      return call(method, path, body: body, query: query, timeout: timeout);
    }
    final api = store.api;
    if (api == null) return Future.error(const ApiError(401));
    return api.call(method, path, body: body, query: query, timeout: timeout);
  }

  void _watch() {
    final api = store.api;
    final online = store.connected;
    final switched = !identical(api, _api);
    final returned = online && !_online;
    _api = api;
    _online = online;
    if (switched) {
      _generation++;
      _stopPolling();
      overview = null;
      memory = null;
      departments = [];
      lastDiagnostic = null;
      activePendingAction = null;
      lastChatReply = null;
      loaded = false;
      loading = false;
      unavailable = false;
      error = null;
      _changed();
    }
    if ((switched || (returned && !loading)) &&
        (api != null || _call != null)) {
      unawaited(load());
    }
  }

  bool get hasRunningProjects => departments.any((d) => d.hasRunningProject);

  void _syncPolling() {
    if (!enablePolling || _disposed) {
      _stopPolling();
      return;
    }
    if (hasRunningProjects) {
      _pollTimer ??= Timer.periodic(
        const Duration(milliseconds: 3500),
        (_) => unawaited(_pollRunningDepartments()),
      );
    } else {
      _stopPolling();
    }
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _pollRunningDepartments() async {
    if (_disposed) return;
    final runningIds = [
      for (final dept in departments)
        if (dept.hasRunningProject) dept.id,
    ];
    if (runningIds.isEmpty) {
      _stopPolling();
      return;
    }
    for (final id in runningIds) {
      if (_disposed) return;
      try {
        await refreshDepartmentProjects(id, silent: true);
      } catch (_) {
        // Keep polling gracefully on transient network blips.
      }
    }
    _syncPolling();
  }

  Future<void> load() async {
    final generation = ++_generation;
    loading = true;
    _changed();
    try {
      final overviewFuture = send('GET', '/api/mentor/supervisor/overview');
      final departmentsFuture = send('GET', '/api/mentor/departments');
      final memoryFuture = send(
        'GET',
        '/api/mentor/supervisor/memory',
      ).catchError((Object _) => <String, dynamic>{});

      final results = await Future.wait<Json>([
        overviewFuture,
        departmentsFuture,
        memoryFuture,
      ]);
      if (_disposed || generation != _generation) return;

      overview = MentorOverview.fromJson(results[0]);
      departments = [
        for (final item in objects(results[1]['departments']))
          MentorDepartmentSummary.fromJson(item),
      ];
      final memoryJson = results[2];
      if (memoryJson.containsKey('learningsCount') ||
          memoryJson.containsKey('mistakesCount')) {
        memory = MentorMemorySummary.fromJson(memoryJson);
      } else {
        memory = overview?.memorySummary;
      }

      // Surface latest pending action from factory thread if none is active.
      if (activePendingAction == null) {
        final messages = overview?.factoryThread?.messages ?? const [];
        for (final msg in messages.reversed) {
          final pending = msg.pendingAction;
          if (pending != null && pending.isPending) {
            activePendingAction = pending;
            break;
          }
        }
      }

      error = null;
      unavailable = false;
      loaded = true;
      _syncPolling();
    } catch (failure) {
      if (_disposed || generation != _generation) return;
      unavailable =
          failure is ApiError &&
          (failure.status == 403 || failure.status == 404);
      error = unavailable
          ? failure is ApiError && failure.status == 403
                ? 'У этого телефона нет доступа к Няньке 6.5.'
                : 'Обновите OpenMausBot на компьютере до Няньки 6.5.'
          : 'Не удалось загрузить состояние Няньки. ${readable(failure)}';
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        _changed();
      }
    }
  }

  Future<void> refreshMemory() async {
    try {
      final result = await send('GET', '/api/mentor/supervisor/memory');
      if (_disposed) return;
      memory = MentorMemorySummary.fromJson(result);
      _changed();
    } catch (_) {
      // Keep previous memory summary if refresh fails.
    }
  }

  Future<MentorDiagnosticReport?> diagnose({
    String? complaint,
    String? targetBotId,
    String? targetDepartmentId,
    String? threadId,
  }) async {
    if (diagnosing) return null;
    diagnosing = true;
    actionResultMessage = null;
    _changed();
    try {
      final payload = <String, dynamic>{
        'autoFix': true,
        if (complaint != null && complaint.trim().isNotEmpty)
          'complaint': complaint.trim(),
        if (targetBotId != null && targetBotId.isNotEmpty)
          'targetBotId': targetBotId,
        if (targetDepartmentId != null && targetDepartmentId.isNotEmpty)
          'targetDepartmentId': targetDepartmentId,
        if (threadId != null && threadId.isNotEmpty) 'threadId': threadId,
      };
      final result = await send(
        'POST',
        '/api/mentor/supervisor/diagnose',
        body: payload,
        timeout: const Duration(seconds: 90),
      );
      if (_disposed) return null;

      final reportJson =
          object(result['report']) ?? object(result['diagnostic']);
      final report = reportJson == null
          ? null
          : MentorDiagnosticReport.fromJson(reportJson);
      lastDiagnostic = report;

      final pendingJson = object(result['pendingAction']);
      final pending = pendingJson != null
          ? MentorPendingAction.fromJson(pendingJson)
          : report?.pendingAction;
      if (pending != null && pending.isPending) {
        activePendingAction = pending;
      } else if (report?.autoFixed == true) {
        activePendingAction = null;
      }

      final mentorMsgJson = object(result['mentorMessage']);
      if (mentorMsgJson != null) {
        lastChatReply = MentorSupervisorMessage.fromJson(mentorMsgJson);
      }

      _changed();
      unawaited(load());
      return report;
    } finally {
      if (!_disposed) {
        diagnosing = false;
        _changed();
      }
    }
  }

  Future<({bool ok, String message, String? projectId})> confirmAction(
    String actionId,
  ) async {
    confirmingAction = true;
    _changed();
    try {
      final result = await send(
        'POST',
        '/api/mentor/supervisor/confirm-action',
        body: {'actionId': actionId},
        timeout: const Duration(seconds: 90),
      );
      final ok = result['ok'] == true;
      final message =
          field(result, 'message') ??
          (ok ? 'Действие выполнено.' : 'Не удалось выполнить действие.');
      final projectId = field(result, 'projectId');
      if (!_disposed) {
        actionResultOk = ok;
        actionResultMessage = message;
        if (activePendingAction?.id == actionId) {
          activePendingAction = activePendingAction?.copyWith(
            status: 'executed',
          );
        }
        _changed();
        unawaited(load());
      }
      return (ok: ok, message: message, projectId: projectId);
    } finally {
      if (!_disposed) {
        confirmingAction = false;
        _changed();
      }
    }
  }

  void dismissPendingAction() {
    if (activePendingAction == null) return;
    activePendingAction = null;
    _changed();
  }

  Future<String> fixIncident(String incidentId) async {
    final result = await send(
      'POST',
      '/api/mentor/supervisor/incidents/${routeId(incidentId)}/fix',
      timeout: const Duration(seconds: 90),
    );
    final report = field(result, 'report') ?? 'Проверка инцидента завершена.';
    if (!_disposed) {
      actionResultOk = result['ok'] != false;
      actionResultMessage = report;
      _changed();
      unawaited(load());
    }
    return report;
  }

  Future<MentorSupervisorMessage?> sendChat(
    String message, {
    String? threadId,
    String? targetBotId,
    String? targetDepartmentId,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty || sendingChat) return null;
    sendingChat = true;
    _changed();
    try {
      final result = await send(
        'POST',
        '/api/mentor/supervisor/chat',
        body: {
          'message': trimmed,
          if (threadId != null && threadId.isNotEmpty) 'threadId': threadId,
          if (targetBotId != null && targetBotId.isNotEmpty)
            'targetBotId': targetBotId,
          if (targetDepartmentId != null && targetDepartmentId.isNotEmpty)
            'targetDepartmentId': targetDepartmentId,
        },
        timeout: const Duration(seconds: 90),
      );
      if (_disposed) return null;
      final msgJson = object(result['mentorMessage']);
      final reply = msgJson == null
          ? null
          : MentorSupervisorMessage.fromJson(msgJson);
      lastChatReply = reply;

      final diagJson = object(result['diagnostic']);
      if (diagJson != null) {
        lastDiagnostic = MentorDiagnosticReport.fromJson(diagJson);
      }
      final pendingJson = object(result['pendingAction']);
      if (pendingJson != null) {
        final pending = MentorPendingAction.fromJson(pendingJson);
        if (pending.isPending) activePendingAction = pending;
      }
      _changed();
      unawaited(load());
      return reply;
    } finally {
      if (!_disposed) {
        sendingChat = false;
        _changed();
      }
    }
  }

  MentorDepartmentSummary? departmentById(String id) {
    for (final dept in departments) {
      if (dept.id == id) return dept;
    }
    return null;
  }

  Future<List<DepartmentProjectBoard>> refreshDepartmentProjects(
    String departmentId, {
    bool silent = false,
  }) async {
    final result = await send(
      'GET',
      '/api/mentor/departments/${routeId(departmentId)}/projects',
    );
    final projects = [
      for (final item in objects(result['projects']))
        DepartmentProjectBoard.fromJson(item),
    ];
    if (_disposed) return projects;
    final idx = departments.indexWhere((d) => d.id == departmentId);
    if (idx >= 0) {
      final updated = departments[idx].copyWith(latestProjects: projects);
      departments = [...departments]..[idx] = updated;
      if (!silent) _syncPolling();
      _changed();
    }
    return projects;
  }

  Future<DepartmentProjectBoard> runDepartmentProject(
    String departmentId,
    String goal, {
    String? title,
  }) async {
    final result = await send(
      'POST',
      '/api/mentor/departments/${routeId(departmentId)}/projects/run',
      body: {
        'goal': goal.trim(),
        'mode': 'run',
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      },
      timeout: const Duration(seconds: 60),
    );
    final board = DepartmentProjectBoard.fromJson(
      object(result['project']) ?? const {},
    );
    if (!_disposed) {
      final idx = departments.indexWhere((d) => d.id == departmentId);
      if (idx >= 0) {
        final current = departments[idx];
        final rest = [
          for (final item in current.latestProjects)
            if (item.projectId != board.projectId) item,
        ];
        departments = [...departments]
          ..[idx] = current.copyWith(latestProjects: [board, ...rest]);
      }
      _syncPolling();
      _changed();
    }
    return board;
  }

  /// Streams an output file from `/api/mentor/departments/:id/outputs/:filename`
  /// onto disk using the active connection (direct LAN or encrypted relay).
  Future<FileDownload> downloadOutput(
    String departmentId,
    DepartmentOutputFile file, {
    void Function(double? share)? onProgress,
  }) async {
    if (_downloadFile case final custom?) {
      return custom(departmentId, file, onProgress: onProgress);
    }
    final api = store.api;
    if (api == null) throw const ApiError(401);

    final String requestPath;
    if (file.url.startsWith('/api/mentor/departments/')) {
      requestPath = file.url;
    } else {
      final rawName = file.relativePath.isNotEmpty
          ? file.relativePath
          : file.name;
      final segments = rawName
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty && s != '.' && s != '..')
          .map(Uri.encodeComponent)
          .join('/');
      requestPath =
          '/api/mentor/departments/${routeId(departmentId)}/outputs/$segments';
    }

    final url = Uri.parse('${api.origin.origin}$requestPath');
    if (url.origin != api.origin.origin || !url.path.startsWith('/api/')) {
      throw const FormatException('Некорректный адрес файла.');
    }

    final tempDir = await Directory(
      '${(await getTemporaryDirectory()).path}/mentor_outputs/${requestId()}',
    ).create(recursive: true);
    final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._\-\u0400-\u04FF]+'), '_');
    final target = File(
      '${tempDir.path}/${safeName.isEmpty ? 'output.bin' : safeName}',
    );

    final http = api.createHttpClient();
    IOSink? sink;
    try {
      final request = await http.openUrl('GET', url);
      request.followRedirects = false;
      if (api.token != null) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${api.token}',
        );
      }
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw ApiError(response.statusCode);
      }
      final total = response.contentLength;
      if (total > _maxOutputBytes) {
        request.abort();
        throw const FormatException('Файл слишком большой для загрузки.');
      }
      sink = target.openWrite();
      var received = 0;
      onProgress?.call(total > 0 ? 0 : null);
      await for (final chunk in response.timeout(const Duration(seconds: 90))) {
        received += chunk.length;
        if (received > _maxOutputBytes) {
          throw const FormatException('Файл слишком большой для загрузки.');
        }
        sink.add(chunk);
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.flush();
      return FileDownload(target, file.name, file.mimeType, received);
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    } finally {
      await sink?.close();
      http.close(force: true);
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopPolling();
    store.removeListener(_watch);
    super.dispose();
  }
}
