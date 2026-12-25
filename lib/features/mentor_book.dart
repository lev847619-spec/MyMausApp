import 'dart:async';
import 'dart:convert';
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

/// State and API bridge for Mentor 7.0 (Zero-Effort Philosophy).
///
/// Mirrors the server endpoints on `openmausbot-local`:
/// - `GET /api/mentor/supervisor/overview`
/// - `GET /api/mentor/supervisor/memory`
/// - `GET /api/mentor/supervisor/attention`
/// - `POST /api/mentor/supervisor/attention/:id/dismiss`
/// - `GET /api/mentor/supervisor/events`
/// - `POST /api/mentor/supervisor/diagnose`
/// - `POST /api/mentor/supervisor/confirm-action`
/// - `POST /api/mentor/supervisor/chat`
/// - `POST /api/mentor/supervisor/incidents/:id/fix`
/// - `GET /api/mentor/skills`
/// - `GET /api/mentor/departments`
/// - `GET /api/mentor/departments/:id/skills`
/// - `GET /api/mentor/departments/:id/export`
/// - `POST /api/mentor/departments/import`
/// - `GET /api/mentor/departments/:id/projects`
/// - `GET /api/mentor/departments/:id/projects/:projectId/audit`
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
  List<MentorAttentionItem> attentionItems = [];
  String? dismissingAttentionId;
  String? actingAttentionId;
  List<MentorBusEvent> recentEvents = [];
  bool loadingEvents = false;
  List<MentorSkillEntry> allSkills = [];
  Map<String, List<MentorSkillEntry>> departmentSkills = {};
  Map<String, DepartmentProjectAuditData> projectAudits = {};
  Set<String> loadingAudits = {};
  bool importingPack = false;
  String? exportingDepartmentId;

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
    if (!value) {
      if (memory == null) unawaited(refreshMemory());
      if (recentEvents.isEmpty) unawaited(refreshEvents());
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
      attentionItems = [];
      dismissingAttentionId = null;
      actingAttentionId = null;
      recentEvents = [];
      loadingEvents = false;
      allSkills = [];
      departmentSkills = {};
      projectAudits = {};
      loadingAudits = {};
      importingPack = false;
      exportingDepartmentId = null;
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
      final attentionFuture = send(
        'GET',
        '/api/mentor/supervisor/attention',
      ).catchError((Object _) => <String, dynamic>{});
      final skillsFuture = send(
        'GET',
        '/api/mentor/skills',
      ).catchError((Object _) => <String, dynamic>{});

      final results = await Future.wait<Json>([
        overviewFuture,
        departmentsFuture,
        memoryFuture,
        attentionFuture,
        skillsFuture,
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

      final attentionJson = results[3];
      if (attentionJson.containsKey('items')) {
        attentionItems = [
          for (final item in objects(attentionJson['items']))
            MentorAttentionItem.fromJson(item),
        ].where(
          (item) => !isProtectedStudyBot(id: item.botId, name: item.title),
        ).toList();
      } else {
        attentionItems = overview?.attentionQueue ?? const [];
      }

      final skillsJson = results[4];
      if (skillsJson.containsKey('skills')) {
        allSkills = [
          for (final item in objects(skillsJson['skills']))
            MentorSkillEntry.fromJson(item),
        ];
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
                ? 'У этого телефона нет доступа к Няньке 7.0.'
                : 'Обновите OpenMausBot на компьютере до Няньки 7.0.'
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

  Future<List<MentorAttentionItem>> refreshAttention() async {
    try {
      final result = await send('GET', '/api/mentor/supervisor/attention');
      if (_disposed) return attentionItems;
      attentionItems = [
        for (final item in objects(result['items']))
          MentorAttentionItem.fromJson(item),
      ].where(
        (item) => !isProtectedStudyBot(id: item.botId, name: item.title),
      ).toList();
      _changed();
    } catch (_) {
      // Keep existing attention queue on transient errors.
    }
    return attentionItems;
  }

  Future<bool> dismissAttention(String attentionId) async {
    if (dismissingAttentionId != null) return false;
    dismissingAttentionId = attentionId;
    _changed();
    try {
      final result = await send(
        'POST',
        '/api/mentor/supervisor/attention/${routeId(attentionId)}/dismiss',
      );
      final ok = result['ok'] != false;
      if (!_disposed && ok) {
        attentionItems = [
          for (final item in attentionItems)
            if (item.id != attentionId) item,
        ];
        if (activePendingAction != null &&
            'pending:${activePendingAction!.id}' == attentionId) {
          activePendingAction = null;
        }
      }
      return ok;
    } finally {
      if (!_disposed) {
        dismissingAttentionId = null;
        _changed();
      }
    }
  }

  Future<List<MentorBusEvent>> refreshEvents({
    String? projectId,
    String? departmentId,
    int limit = 40,
  }) async {
    loadingEvents = true;
    _changed();
    try {
      final result = await send(
        'GET',
        '/api/mentor/supervisor/events',
        query: {
          'limit': '$limit',
          if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
          if (departmentId != null && departmentId.isNotEmpty)
            'departmentId': departmentId,
        },
      );
      if (_disposed) return recentEvents;
      recentEvents = [
        for (final item in objects(result['events']))
          MentorBusEvent.fromJson(item),
      ];
      return recentEvents;
    } catch (_) {
      return recentEvents;
    } finally {
      if (!_disposed) {
        loadingEvents = false;
        _changed();
      }
    }
  }

  Future<List<MentorSkillEntry>> refreshAllSkills() async {
    try {
      final result = await send('GET', '/api/mentor/skills');
      if (_disposed) return allSkills;
      allSkills = [
        for (final item in objects(result['skills']))
          MentorSkillEntry.fromJson(item),
      ];
      _changed();
    } catch (_) {
      // Keep existing skills cache on failure.
    }
    return allSkills;
  }

  List<MentorSkillEntry> skillsForDepartment(String departmentId) {
    final cached = departmentSkills[departmentId];
    if (cached != null) return cached;
    return [
      for (final skill in allSkills)
        if (skill.departmentId == departmentId) skill,
    ];
  }

  Future<List<MentorSkillEntry>> refreshDepartmentSkills(
    String departmentId,
  ) async {
    try {
      final result = await send(
        'GET',
        '/api/mentor/departments/${routeId(departmentId)}/skills',
      );
      final skills = [
        for (final item in objects(result['skills']))
          MentorSkillEntry.fromJson(item),
      ];
      if (!_disposed) {
        departmentSkills = {...departmentSkills, departmentId: skills};
        _changed();
      }
      return skills;
    } catch (_) {
      return skillsForDepartment(departmentId);
    }
  }

  String _auditKey(String departmentId, String projectId) =>
      '$departmentId:$projectId';

  DepartmentProjectAuditData? auditForProject(
    String departmentId,
    String projectId,
  ) => projectAudits[_auditKey(departmentId, projectId)];

  bool isLoadingAudit(String departmentId, String projectId) =>
      loadingAudits.contains(_auditKey(departmentId, projectId));

  Future<DepartmentProjectAuditData?> refreshProjectAudit(
    String departmentId,
    String projectId,
  ) async {
    final key = _auditKey(departmentId, projectId);
    if (loadingAudits.contains(key)) return projectAudits[key];
    loadingAudits = {...loadingAudits, key};
    _changed();
    try {
      final result = await send(
        'GET',
        '/api/mentor/departments/${routeId(departmentId)}/projects/${routeId(projectId)}/audit',
      );
      final data = DepartmentProjectAuditData.fromJson(result);
      if (!_disposed) {
        projectAudits = {...projectAudits, key: data};
      }
      return data;
    } catch (_) {
      return projectAudits[key];
    } finally {
      if (!_disposed) {
        loadingAudits = {...loadingAudits}..remove(key);
        _changed();
      }
    }
  }

  Future<({Json pack, String fileName, String prettyJson})>
  fetchDepartmentAgentPack(String departmentId) async {
    exportingDepartmentId = departmentId;
    _changed();
    try {
      final pack = await send(
        'GET',
        '/api/mentor/departments/${routeId(departmentId)}/export',
      );
      final prettyJson = const JsonEncoder.withIndent('  ').convert(pack);
      final safeSlug = departmentId.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]+'),
        '_',
      );
      final fileName =
          '${safeSlug.isEmpty ? 'department' : safeSlug}.agentpack.json';
      return (pack: pack, fileName: fileName, prettyJson: prettyJson);
    } finally {
      if (!_disposed) {
        exportingDepartmentId = null;
        _changed();
      }
    }
  }

  Future<FileDownload> writeAgentPackTempFile(
    String fileName,
    String prettyJson,
  ) async {
    final tempDir = await Directory(
      '${(await getTemporaryDirectory()).path}/mentor_exports/${requestId()}',
    ).create(recursive: true);
    final safeName = fileName.replaceAll(
      RegExp(r'[^A-Za-z0-9._\-\u0400-\u04FF]+'),
      '_',
    );
    final target = File(
      '${tempDir.path}/${safeName.isEmpty ? 'department.agentpack.json' : safeName}',
    );
    final bytes = utf8.encode('$prettyJson\n');
    await target.writeAsBytes(bytes, flush: true);
    return FileDownload(target, fileName, 'application/json', bytes.length);
  }

  Json parseAgentPackBytes(List<int> bytes) {
    var text = utf8.decode(bytes, allowMalformed: false);
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'openmausbot.agentpack') {
      throw const FormatException(
        'Выберите корректный файл .agentpack (JSON формата openmausbot.agentpack).',
      );
    }
    return decoded;
  }

  Future<AgentPackImportResult> importDepartmentAgentPack(
    Json rawPack, {
    String? nameOverride,
  }) async {
    importingPack = true;
    _changed();
    try {
      final result = await send(
        'POST',
        '/api/mentor/departments/import',
        body: {
          'pack': rawPack,
          if (nameOverride != null && nameOverride.trim().isNotEmpty)
            'nameOverride': nameOverride.trim(),
        },
        timeout: const Duration(seconds: 60),
      );
      final parsed = AgentPackImportResult.fromJson(result);
      if (!_disposed) {
        final importedDept = parsed.department;
        if (importedDept != null) {
          final rest = [
            for (final d in departments)
              if (d.id != importedDept.id) d,
          ];
          departments = [importedDept, ...rest];
        }
        actionResultOk = parsed.ok;
        actionResultMessage = importedDept == null
            ? 'Отдел импортирован из .agentpack.'
            : 'Импортирован отдел «${importedDept.name}» (агентов: ${parsed.importedBotsCount}, навыков: ${parsed.importedSkillsCount}).';
        _changed();
        unawaited(load());
      }
      return parsed;
    } finally {
      if (!_disposed) {
        importingPack = false;
        _changed();
      }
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
