import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../chat/file_kinds.dart';
import '../ui_common.dart';
import '../workspace.dart';
import 'mentor_book.dart';
import 'mentor_department_page.dart';
import 'mentor_models.dart';

typedef MentorAgentPackPicker =
    Future<({String name, List<int> bytes})?> Function();

/// Main Mentor 7.0 mobile hub («Философия нуля усилий», Obsidian style).
///
/// - Defaults to calm Client Mode: clean «Система готова» header, top
///   «Требует внимания» card ONLY when 1-click user decisions exist,
///   departments with DAG/Quality Gate status, ready files, `.agentpack`
///   import, and a prominent «Что-то не так» button.
/// - «Показать детали» reveals Engineering View (Builtin / Pi / OpenCode opt-in
///   slots, GoModel status, skills & memory counters, and live EventBus feed).
/// - Blind-test rule: never renders manual «Соединить с ...» buttons.
class MentorPage extends StatefulWidget {
  const MentorPage({
    super.key,
    required this.store,
    this.book,
    this.pickAgentPack,
  });

  final Workspace store;

  /// Optional injected [MentorBook] for tests or shared state.
  final MentorBook? book;

  /// Optional injected `.agentpack` file picker for tests.
  final MentorAgentPackPicker? pickAgentPack;

  @override
  State<MentorPage> createState() => _MentorPageState();
}

class _MentorPageState extends State<MentorPage> {
  MentorBook? _ownBook;
  final _chatController = TextEditingController();
  String? _busyOutputKey;
  String? _actingAttentionId;

  MentorBook get book => widget.book ?? (_ownBook ??= MentorBook(widget.store));

  @override
  void initState() {
    super.initState();
    if (!book.loaded) unawaited(book.load());
  }

  @override
  void dispose() {
    _chatController.dispose();
    _ownBook?.dispose();
    super.dispose();
  }

  Future<void> _runDiagnose() async {
    try {
      await book.diagnose();
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось выполнить проверку: ${readable(failure)}');
      }
    }
  }

  Future<void> _confirmPending(MentorPendingAction action) async {
    try {
      final result = await book.confirmAction(action.id);
      if (mounted) {
        notice(context, result.message);
      }
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось выполнить действие: ${readable(failure)}');
      }
    }
  }

  Future<void> _sendQuickMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty || book.sendingChat) return;
    _chatController.clear();
    try {
      await book.sendChat(text);
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось отправить запрос: ${readable(failure)}');
      }
    }
  }

  Future<void> _openDepartmentById(String departmentId) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              MentorDepartmentPage(book: book, departmentId: departmentId),
        ),
      );

  Future<void> _openDepartment(MentorDepartmentSummary dept) =>
      _openDepartmentById(dept.id);

  Future<void> _handleAttentionAction(MentorAttentionItem item) async {
    if (_actingAttentionId != null) return;
    if (item.isPendingAction) {
      setState(() => _actingAttentionId = item.id);
      try {
        final result = await book.confirmAction(item.pendingActionId!);
        if (mounted) notice(context, result.message);
      } catch (failure) {
        if (mounted) {
          notice(
            context,
            'Не удалось выполнить действие: ${readable(failure)}',
          );
        }
      } finally {
        if (mounted) setState(() => _actingAttentionId = null);
      }
      return;
    }

    if (item.isIncident) {
      setState(() => _actingAttentionId = item.id);
      try {
        final report = await book.fixIncident(item.incidentId!);
        if (mounted) notice(context, report);
      } catch (failure) {
        if (mounted) {
          notice(context, 'Не удалось починить: ${readable(failure)}');
        }
      } finally {
        if (mounted) setState(() => _actingAttentionId = null);
      }
      return;
    }

    if (item.hasDepartment) {
      await _openDepartmentById(item.departmentId!);
      return;
    }

    setState(() => _actingAttentionId = item.id);
    try {
      await book.diagnose(
        targetBotId: item.botId,
        targetDepartmentId: item.departmentId,
      );
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось выполнить проверку: ${readable(failure)}');
      }
    } finally {
      if (mounted) setState(() => _actingAttentionId = null);
    }
  }

  Future<void> _dismissAttention(MentorAttentionItem item) async {
    try {
      await book.dismissAttention(item.id);
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось скрыть карточку: ${readable(failure)}');
      }
    }
  }

  Future<({String name, List<int> bytes})?> _defaultPickAgentPack() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return null;
    final picked = files.first;
    return (name: picked.name, bytes: await picked.readAsBytes());
  }

  Future<void> _importAgentPack() async {
    if (book.importingPack) return;
    try {
      final picker = widget.pickAgentPack ?? _defaultPickAgentPack;
      final picked = await picker();
      if (picked == null || !mounted) return;
      final rawPack = book.parseAgentPackBytes(picked.bytes);
      final result = await book.importDepartmentAgentPack(rawPack);
      if (mounted) {
        final name = result.department?.name ?? 'Отдел';
        notice(
          context,
          'Импортирован отдел «$name» (агентов: ${result.importedBotsCount}, навыков: ${result.importedSkillsCount}).',
        );
      }
    } catch (failure) {
      if (mounted) {
        notice(
          context,
          'Не удалось импортировать .agentpack: ${readable(failure)}',
        );
      }
    }
  }

  Future<void> _openOutput(
    String departmentId,
    DepartmentOutputFile file, {
    bool downloadOnly = false,
  }) async {
    final key = '$departmentId:${file.relativePath}:${file.name}:$downloadOnly';
    if (_busyOutputKey != null) return;
    setState(() => _busyOutputKey = key);
    try {
      await openDepartmentOutputFile(
        context,
        book,
        departmentId,
        file,
        downloadOnly: downloadOnly,
      );
    } finally {
      if (mounted) setState(() => _busyOutputKey = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (context, _) {
      final palette = MentorPalette.of(context);
      final showDetails = !book.clientMode;
      final overview = book.overview;
      final memory = book.memory ?? overview?.memorySummary;
      final recentOutputs = <(MentorDepartmentSummary, DepartmentOutputFile)>[
        for (final dept in book.departments)
          for (final file
              in dept.latestProject?.outputFiles ??
                  const <DepartmentOutputFile>[])
            (dept, file),
      ];

      return Scaffold(
        backgroundColor: palette.bg,
        appBar: AppBar(
          backgroundColor: palette.bg,
          foregroundColor: palette.ink,
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 20),
              SizedBox(width: 8),
              Text('Нянька 7.0'),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => unawaited(book.toggleDetails()),
              style: TextButton.styleFrom(foregroundColor: palette.ink),
              icon: Icon(
                showDetails
                    ? Icons.visibility_off_outlined
                    : Icons.tune_rounded,
                size: 18,
              ),
              label: Text(showDetails ? 'Скрыть детали' : 'Показать детали'),
            ),
            IconButton(
              tooltip: 'Обновить',
              onPressed: book.loading ? null : () => unawaited(book.load()),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: book.load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    children: [
                      if (book.loading && !book.loaded)
                        const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else ...[
                        if (book.error case final err?) ...[
                          _ErrorBanner(
                            message: err,
                            palette: palette,
                            onRetry: book.unavailable
                                ? null
                                : () => unawaited(book.load()),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (book.attentionItems.isNotEmpty) ...[
                          _AttentionQueueCard(
                            items: book.attentionItems,
                            actingId: _actingAttentionId,
                            dismissingId: book.dismissingAttentionId,
                            palette: palette,
                            onAction: (item) =>
                                unawaited(_handleAttentionAction(item)),
                            onDismiss: (item) =>
                                unawaited(_dismissAttention(item)),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _HeroStatusCard(
                          overview: overview,
                          departments: book.departments,
                          attentionCount: book.attentionItems.length,
                          diagnosing: book.diagnosing,
                          showDetails: showDetails,
                          palette: palette,
                          onDiagnose: _runDiagnose,
                          onToggleDetails: () =>
                              unawaited(book.toggleDetails()),
                        ),
                        if (book.actionResultMessage case final msg?) ...[
                          const SizedBox(height: 12),
                          _ActionOutcomeBanner(
                            message: msg,
                            ok: book.actionResultOk,
                            palette: palette,
                          ),
                        ],
                        if (book.lastDiagnostic case final report?) ...[
                          const SizedBox(height: 12),
                          _DiagnosticCard(
                            report: report,
                            showDetails: showDetails,
                            palette: palette,
                          ),
                        ],
                        if (book.activePendingAction case final pending?
                            when pending.isPending &&
                                !book.attentionItems.any(
                                  (a) => a.pendingActionId == pending.id,
                                )) ...[
                          const SizedBox(height: 12),
                          _PendingActionCard(
                            action: pending,
                            confirming: book.confirmingAction,
                            palette: palette,
                            onConfirm: () =>
                                unawaited(_confirmPending(pending)),
                            onDismiss: book.dismissPendingAction,
                          ),
                        ],
                        if (book.lastChatReply case final reply?) ...[
                          const SizedBox(height: 12),
                          _LastReplyCard(reply: reply, palette: palette),
                        ],
                        if (showDetails) ...[
                          const SizedBox(height: 16),
                          _EngineeringPanel(
                            overview: overview,
                            memory: memory,
                            skillsCount: book.allSkills.isNotEmpty
                                ? book.allSkills.length
                                : (overview?.skillsCount ?? 0),
                            events: book.recentEvents,
                            loadingEvents: book.loadingEvents,
                            palette: palette,
                            onRefreshEvents: () =>
                                unawaited(book.refreshEvents()),
                            onFixIncident: (id) => unawaited(
                              book.fixIncident(id).catchError((Object failure) {
                                if (mounted) {
                                  notice(context, readable(failure));
                                }
                                return '';
                              }),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: _SectionHeader(
                                title: 'Отделы и проекты',
                                trailing: book.departments.isEmpty
                                    ? null
                                    : '${book.departments.length}',
                                palette: palette,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              key: const ValueKey(
                                'mentor-import-agentpack-button',
                              ),
                              onPressed: book.importingPack
                                  ? null
                                  : () => unawaited(_importAgentPack()),
                              style: TextButton.styleFrom(
                                foregroundColor: palette.ink,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                              icon: book.importingPack
                                  ? const SizedBox.square(
                                      dimension: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.file_upload_outlined,
                                      size: 16,
                                    ),
                              label: const Text(
                                'Импорт .agentpack',
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (book.departments.isEmpty)
                          _EmptyCard(
                            text:
                                'Отделов пока нет. Напишите Няньке ниже, какую задачу хотите поручить — она соберёт нужную команду.',
                            palette: palette,
                          )
                        else
                          for (final dept in book.departments) ...[
                            _DepartmentCard(
                              dept: dept,
                              palette: palette,
                              onTap: () => unawaited(_openDepartment(dept)),
                            ),
                            const SizedBox(height: 10),
                          ],
                        if (recentOutputs.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _SectionHeader(
                            title: 'Готовые результаты',
                            trailing: '${recentOutputs.length}',
                            palette: palette,
                          ),
                          const SizedBox(height: 8),
                          for (final (dept, file) in recentOutputs.take(6)) ...[
                            _QuickOutputCard(
                              departmentName: dept.name,
                              file: file,
                              palette: palette,
                              busy:
                                  _busyOutputKey != null &&
                                  _busyOutputKey!.startsWith(
                                    '${dept.id}:${file.relativePath}:${file.name}:',
                                  ),
                              onOpen: () => unawaited(_openOutput(dept.id, file)),
                              onDownload: () => unawaited(
                                _openOutput(dept.id, file, downloadOnly: true),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                        if (overview != null &&
                            overview.botThreads.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _SectionHeader(
                            title: 'Боты под присмотром',
                            trailing: '${overview.botThreads.length}',
                            palette: palette,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: Column(
                              children: [
                                for (var i = 0;
                                    i < overview.botThreads.length;
                                    i++) ...[
                                  if (i > 0)
                                    Divider(
                                      color: palette.hairline,
                                      height: 1,
                                    ),
                                  _BotSummaryRow(
                                    thread: overview.botThreads[i],
                                    palette: palette,
                                    onDiagnose: () => unawaited(
                                      book.diagnose(
                                        targetBotId:
                                            overview.botThreads[i].targetId,
                                        threadId: overview.botThreads[i].id,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              _QuickChatBar(
                controller: _chatController,
                sending: book.sendingChat,
                palette: palette,
                onSend: _sendQuickMessage,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _AttentionQueueCard extends StatelessWidget {
  const _AttentionQueueCard({
    required this.items,
    required this.actingId,
    required this.dismissingId,
    required this.palette,
    required this.onAction,
    required this.onDismiss,
  });

  final List<MentorAttentionItem> items;
  final String? actingId;
  final String? dismissingId;
  final MentorPalette palette;
  final void Function(MentorAttentionItem item) onAction;
  final void Function(MentorAttentionItem item) onDismiss;

  String _kindLabel(String kind) => switch (kind) {
    'pending_action' => 'Подтверждение',
    'incident' => 'Сбой',
    'quality_gate_escalation' => 'ОТК',
    _ => 'Проект',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('mentor-attention-queue-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.raised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.warn.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: palette.warn,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Требует внимания',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.warn.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                    color: palette.warn,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: 10),
              Divider(color: palette.hairline, height: 1),
              const SizedBox(height: 10),
            ],
            _buildItem(context, items[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, MentorAttentionItem item) {
    final tone = item.isHighPriority ? palette.danger : palette.warn;
    final busyAction = actingId == item.id;
    final busyDismiss = dismissingId == item.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                item.title,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _kindLabel(item.kind),
                style: TextStyle(
                  color: tone,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (item.description.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            item.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: palette.muted, fontSize: 13, height: 1.35),
          ),
        ],
        if (item.risk case final risk?) ...[
          const SizedBox(height: 4),
          Text(
            risk.reversible
                ? '${risk.label} · Можно откатить'
                : risk.label,
            style: TextStyle(color: palette.muted, fontSize: 11.5),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: ValueKey('attention-action-${item.id}'),
                onPressed: (busyAction || busyDismiss)
                    ? null
                    : () => onAction(item),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.accent,
                  foregroundColor: palette.accentInk,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: busyAction
                    ? SizedBox.square(
                        dimension: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.accentInk,
                        ),
                      )
                    : Text(
                        item.actionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: ValueKey('attention-dismiss-${item.id}'),
              onPressed: (busyAction || busyDismiss)
                  ? null
                  : () => onDismiss(item),
              style: TextButton.styleFrom(foregroundColor: palette.muted),
              child: busyDismiss
                  ? const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Скрыть'),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroStatusCard extends StatelessWidget {
  const _HeroStatusCard({
    required this.overview,
    required this.departments,
    required this.attentionCount,
    required this.diagnosing,
    required this.showDetails,
    required this.palette,
    required this.onDiagnose,
    required this.onToggleDetails,
  });

  final MentorOverview? overview;
  final List<MentorDepartmentSummary> departments;
  final int attentionCount;
  final bool diagnosing;
  final bool showDetails;
  final MentorPalette palette;
  final VoidCallback onDiagnose;
  final VoidCallback onToggleDetails;

  @override
  Widget build(BuildContext context) {
    final goModelOnline = overview?.tierStatus.goModelOnline ?? true;
    final openIncidents = overview?.openIncidentsCount ?? 0;
    final runningCount = departments.where((d) => d.hasRunningProject).length;

    final Color dotColor;
    final String headline;
    final String subtitle;

    if (!goModelOnline) {
      dotColor = palette.warn;
      headline = 'Нужно проверить шлюз';
      subtitle =
          'Локальный шлюз GoModel сейчас не отвечает. Нажмите «Что-то не так» для быстрой проверки.';
    } else if (openIncidents > 0) {
      dotColor = palette.danger;
      headline = 'Есть задача для проверки';
      subtitle =
          'Открытых замечаний: $openIncidents. Нянька может проверить и исправить всё сама.';
    } else if (attentionCount > 0) {
      dotColor = palette.warn;
      headline = 'Нужно решение ($attentionCount)';
      subtitle =
          'Сверху показаны карточки, где нужен ваш 1 клик. Остальные процессы идут тихо в фоне.';
    } else if (runningCount > 0) {
      dotColor = palette.ok;
      headline = 'Система готова · В работе ($runningCount)';
      subtitle =
          'Отделы выполняют задачи в фоне. Готовые файлы и статус ОТК появятся ниже.';
    } else {
      dotColor = palette.ok;
      headline = 'Система готова';
      subtitle =
          'Всё работает спокойно. Поставьте задачу или нажмите «Что-то не так», если нужна помощь.';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  headline,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(color: palette.muted, height: 1.4, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('mentor-diagnose-button'),
                  onPressed: diagnosing ? null : onDiagnose,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: palette.accentInk,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: diagnosing
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.accentInk,
                          ),
                        )
                      : const Icon(Icons.healing_rounded, size: 19),
                  label: Text(
                    diagnosing ? 'Проверяю систему…' : 'Что-то не так',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const ValueKey('mentor-details-toggle'),
                onPressed: onToggleDetails,
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.ink,
                  side: BorderSide(color: palette.hairline),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(showDetails ? 'Клиентский вид' : 'Детали'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DiagnosticCard extends StatelessWidget {
  const _DiagnosticCard({
    required this.report,
    required this.showDetails,
    required this.palette,
  });

  final MentorDiagnosticReport report;
  final bool showDetails;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    final tone = report.autoFixed
        ? palette.ok
        : report.pendingAction != null
        ? palette.warn
        : palette.ink;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                report.autoFixed
                    ? Icons.check_circle_outline_rounded
                    : Icons.troubleshoot_rounded,
                size: 18,
                color: tone,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  report.plainTitle,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.ink),
                ),
              ),
              if (report.autoFixed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.ok.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Исправлено',
                    style: TextStyle(
                      color: palette.ok,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (report.plainExplanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              report.plainExplanation,
              style: TextStyle(color: palette.muted, height: 1.4),
            ),
          ],
          if (report.autoFixSummary case final summary?
              when summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              summary,
              style: TextStyle(color: palette.ok, fontSize: 13.5, height: 1.35),
            ),
          ],
          if (report.findings.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final finding in report.findings.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      finding.severity == 'error'
                          ? Icons.error_outline_rounded
                          : finding.severity == 'warning'
                          ? Icons.warning_amber_rounded
                          : Icons.info_outline_rounded,
                      size: 16,
                      color: finding.severity == 'error'
                          ? palette.danger
                          : finding.severity == 'warning'
                          ? palette.warn
                          : palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            finding.plainSummary.isNotEmpty
                                ? finding.plainSummary
                                : finding.title,
                            style: TextStyle(color: palette.ink, fontSize: 13),
                          ),
                          if (showDetails &&
                              finding.technicalDetail != null &&
                              finding.technicalDetail!.isNotEmpty)
                            Text(
                              finding.technicalDetail!,
                              style: TextStyle(
                                color: palette.muted,
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PendingActionCard extends StatelessWidget {
  const _PendingActionCard({
    required this.action,
    required this.confirming,
    required this.palette,
    required this.onConfirm,
    required this.onDismiss,
  });

  final MentorPendingAction action;
  final bool confirming;
  final MentorPalette palette;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('mentor-confirm-action-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.raised,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.warn.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.touch_app_rounded, color: palette.warn, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  action.label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: palette.ink),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.warn.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  action.risk.label,
                  style: TextStyle(
                    color: palette.warn,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (action.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              action.description,
              style: TextStyle(color: palette.muted, fontSize: 13.5),
            ),
          ],
          if (action.risk.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              action.risk.reversible
                  ? '${action.risk.reason} · Можно откатить'
                  : action.risk.reason,
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('mentor-confirm-action-button'),
                  onPressed: confirming ? null : onConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: palette.accentInk,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: confirming
                      ? SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.accentInk,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(
                    confirming ? 'Выполняю…' : 'Подтвердить в 1 клик',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: confirming ? null : onDismiss,
                style: TextButton.styleFrom(foregroundColor: palette.muted),
                child: const Text('Позже'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EngineeringPanel extends StatelessWidget {
  const _EngineeringPanel({
    required this.overview,
    required this.memory,
    required this.skillsCount,
    required this.events,
    required this.loadingEvents,
    required this.palette,
    required this.onRefreshEvents,
    required this.onFixIncident,
  });

  final MentorOverview? overview;
  final MentorMemorySummary? memory;
  final int skillsCount;
  final List<MentorBusEvent> events;
  final bool loadingEvents;
  final MentorPalette palette;
  final VoidCallback onRefreshEvents;
  final void Function(String incidentId) onFixIncident;

  @override
  Widget build(BuildContext context) {
    final tierStatus = overview?.tierStatus;
    final goModelOnline = tierStatus?.goModelOnline ?? false;
    final routesCount = tierStatus?.availableRoutes.length ?? 0;
    final slots = _resolveVisibleSlots(tierStatus);
    final openIncidents = [
      for (final incident in overview?.incidents ?? const <MentorSupervisorIncident>[])
        if (incident.isOpen) incident,
    ];
    final newestEvents = events.reversed.take(8).toList();

    return Container(
      key: const ValueKey('mentor-engineering-panel'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Инженерный вид',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: palette.ink),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'GoModel',
                  value: goModelOnline ? 'Онлайн ($routesCount)' : 'Офлайн',
                  tone: goModelOnline ? palette.ok : palette.danger,
                  palette: palette,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Навыки 7.0',
                  value: '$skillsCount',
                  tone: skillsCount > 0 ? palette.ok : palette.muted,
                  palette: palette,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Память · Уроки',
                  value: '${memory?.learningsCount ?? 0}',
                  tone: palette.ok,
                  palette: palette,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Память · Ошибки',
                  value: '${memory?.mistakesCount ?? 0}',
                  tone: (memory?.mistakesCount ?? 0) > 0
                      ? palette.warn
                      : palette.muted,
                  palette: palette,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Слоты и харнессы',
            style: TextStyle(
              color: palette.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final slot in slots)
                _SlotChip(slot: slot, palette: palette),
            ],
          ),
          if (tierStatus != null && tierStatus.tiers.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Лестница тиров (1–4)',
              style: TextStyle(
                color: palette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final tier in tierStatus.tiers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.raised,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'T${tier.tier}',
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${tier.label} — ${tier.summary}',
                        style: TextStyle(color: palette.muted, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (memory != null &&
              (memory!.recentLearnings.isNotEmpty ||
                  memory!.recentMistakes.isNotEmpty)) ...[
            const SizedBox(height: 14),
            Divider(color: palette.hairline, height: 1),
            const SizedBox(height: 10),
            Text(
              'Последние записи памяти',
              style: TextStyle(
                color: palette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final entry in memory!.recentLearnings.take(2))
              _MemoryRow(entry: entry, palette: palette),
            for (final entry in memory!.recentMistakes.take(2))
              _MemoryRow(entry: entry, palette: palette),
          ],
          if (openIncidents.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(color: palette.hairline, height: 1),
            const SizedBox(height: 10),
            Text(
              'Открытые инциденты (${openIncidents.length})',
              style: TextStyle(
                color: palette.danger,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final incident in openIncidents.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${incident.targetName}: ${incident.summary}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: palette.ink, fontSize: 12.5),
                      ),
                    ),
                    TextButton(
                      onPressed: () => onFixIncident(incident.id),
                      child: const Text('Починить'),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          Divider(color: palette.hairline, height: 1),
          const SizedBox(height: 10),
          Container(
            key: const ValueKey('mentor-event-bus-panel'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Шина событий (EventBus)',
                        style: TextStyle(
                          color: palette.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (events.isNotEmpty)
                      Text(
                        '${events.length}',
                        style: TextStyle(
                          color: palette.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('mentor-events-refresh-button'),
                      tooltip: 'Обновить события',
                      visualDensity: VisualDensity.compact,
                      onPressed: loadingEvents ? null : onRefreshEvents,
                      icon: loadingEvents
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: palette.muted,
                            ),
                    ),
                  ],
                ),
                if (loadingEvents && newestEvents.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Загружаю события…',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  )
                else if (newestEvents.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'Событий пока нет.',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  )
                else
                  for (final ev in newestEvents)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.card,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: Text(
                              ev.tier != null
                                  ? '${ev.source} · T${ev.tier}'
                                  : ev.source,
                              style: TextStyle(
                                color: palette.ink,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ev.summary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.ink,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  ev.kind,
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 10.5,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<MentorCodingSlot> _resolveVisibleSlots(MentorTierStatus? status) {
    final fromServer = status?.allSlots ?? const <MentorCodingSlot>[];
    final byId = {for (final slot in fromServer) slot.id: slot};
    final result = <MentorCodingSlot>[
      byId['builtin'] ??
          MentorCodingSlot(
            id: 'builtin',
            label: 'Builtin',
            status: (status?.goModelOnline ?? false) ? 'ready' : 'unavailable',
            hint: 'Встроенный контур инструментов',
            available: status?.goModelOnline ?? false,
          ),
      byId['pi'] ??
          const MentorCodingSlot(
            id: 'pi',
            label: 'Pi',
            status: 'standby_slot',
            hint: 'Tier 3 Coding Agent',
            available: false,
          ),
      byId['opencode'] ??
          const MentorCodingSlot(
            id: 'opencode',
            label: 'OpenCode opt-in',
            status: 'standby_slot',
            hint: 'Выключен по умолчанию (opt-in)',
            available: false,
            optIn: true,
          ),
    ];
    for (final slot in fromServer) {
      if (slot.id != 'builtin' &&
          slot.id != 'pi' &&
          slot.id != 'opencode') {
        result.add(slot);
      }
    }
    return result;
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.tone,
    required this.palette,
  });

  final String label;
  final String value;
  final Color tone;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: palette.muted, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tone,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({required this.slot, required this.palette});

  final MentorCodingSlot slot;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    final ready = slot.isReady;
    final tone = ready
        ? palette.ok
        : slot.optIn
        ? palette.muted
        : palette.warn;
    final labelText = slot.optIn && !slot.label.toLowerCase().contains('opt-in')
        ? '${slot.label} opt-in'
        : slot.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            labelText,
            style: TextStyle(
              color: palette.ink,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MemoryRow extends StatelessWidget {
  const _MemoryRow({required this.entry, required this.palette});

  final MentorMemoryEntry entry;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    final isMistake = entry.kind == 'mistake';
    final tone = isMistake ? palette.warn : palette.ok;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isMistake ? Icons.shield_outlined : Icons.lightbulb_outline_rounded,
            size: 15,
            color: tone,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '${entry.title}: ${entry.rule}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _DepartmentCard extends StatelessWidget {
  const _DepartmentCard({
    required this.dept,
    required this.palette,
    required this.onTap,
  });

  final MentorDepartmentSummary dept;
  final MentorPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latest = dept.latestProject;
    final progress = latest?.progress;
    final dag = latest?.dag;
    final filesCount = latest?.outputFiles.length ?? 0;
    final subtitleParts = <String>[
      '${dept.specialistsCount} агент(ов)',
      if (dag != null && dag.totalNodes > 0)
        'DAG ${dag.completedNodes}/${dag.totalNodes}',
      if (filesCount > 0) 'Файлов: $filesCount',
    ];

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.raised,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(dept.icon, style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dept.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: palette.ink),
                        ),
                        Text(
                          subtitleParts.join(' · '),
                          style: TextStyle(color: palette.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: palette.muted),
                ],
              ),
              if (latest != null) ...[
                const SizedBox(height: 10),
                if (latest.qualityGate case final gate?) ...[
                  QualityGateBadge(gate: gate, compact: true),
                  const SizedBox(height: 8),
                ],
                if (progress != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          progress.currentStep.isNotEmpty
                              ? progress.currentStep
                              : latest.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.muted, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${progress.percent}%',
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress.percent / 100,
                      minHeight: 5,
                      backgroundColor: palette.raised,
                      color: latest.isFailed ? palette.danger : palette.ok,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickOutputCard extends StatelessWidget {
  const _QuickOutputCard({
    required this.departmentName,
    required this.file,
    required this.palette,
    required this.busy,
    required this.onOpen,
    required this.onDownload,
  });

  final String departmentName;
  final DepartmentOutputFile file;
  final MentorPalette palette;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final kind = fileKindOf(file.name, file.mimeType);
    final ext = fileExtension(file.name);
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.hairline),
          ),
          child: Row(
            children: [
              FileBadge(kind: kind, extension: ext, busy: busy),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      '$departmentName · ${formatFileSize(file.size)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Скачать',
                onPressed: busy ? null : onDownload,
                icon: Icon(Icons.download_rounded, color: palette.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BotSummaryRow extends StatelessWidget {
  const _BotSummaryRow({
    required this.thread,
    required this.palette,
    required this.onDiagnose,
  });

  final MentorSupervisorThreadSummary thread;
  final MentorPalette palette;
  final VoidCallback onDiagnose;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(
        Icons.smart_toy_outlined,
        color: thread.openIncidentsCount > 0 ? palette.warn : palette.muted,
      ),
      title: Text(
        thread.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: palette.ink, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        thread.openIncidentsCount > 0
            ? 'Замечаний: ${thread.openIncidentsCount}'
            : (thread.subtitle ?? 'Под присмотром Няньки'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: palette.muted, fontSize: 12),
      ),
      trailing: IconButton(
        tooltip: 'Проверить бота',
        onPressed: onDiagnose,
        icon: Icon(Icons.healing_outlined, size: 19, color: palette.muted),
      ),
    );
  }
}

class _LastReplyCard extends StatelessWidget {
  const _LastReplyCard({required this.reply, required this.palette});

  final MentorSupervisorMessage reply;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ответ Няньки',
            style: TextStyle(
              color: palette.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            reply.text,
            style: TextStyle(color: palette.ink, height: 1.4, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ActionOutcomeBanner extends StatelessWidget {
  const _ActionOutcomeBanner({
    required this.message,
    required this.ok,
    required this.palette,
  });

  final String message;
  final bool ok;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    final tone = ok ? palette.ok : palette.danger;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_outline_rounded : Icons.error_outline,
            size: 18,
            color: tone,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: palette.ink, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.palette,
    this.onRetry,
  });

  final String message;
  final MentorPalette palette;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, color: palette.danger, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: palette.ink, fontSize: 13.5),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Повторить')),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.palette,
    this.trailing,
  });

  final String title;
  final MentorPalette palette;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: palette.muted,
              letterSpacing: 0.2,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              color: palette.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text, required this.palette});

  final String text;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.hairline),
      ),
      child: Text(text, style: TextStyle(color: palette.muted, height: 1.4)),
    );
  }
}

class _QuickChatBar extends StatelessWidget {
  const _QuickChatBar({
    required this.controller,
    required this.sending,
    required this.palette,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final MentorPalette palette;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: palette.panel,
        border: Border(top: BorderSide(color: palette.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: TextStyle(color: palette.ink),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Написать Няньке…',
                hintStyle: TextStyle(color: palette.muted),
                filled: true,
                fillColor: palette.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: palette.hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: palette.hairline),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Отправить',
            onPressed: sending ? null : onSend,
            style: IconButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.accentInk,
            ),
            icon: sending
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.accentInk,
                    ),
                  )
                : const Icon(Icons.arrow_upward_rounded),
          ),
        ],
      ),
    );
  }
}
