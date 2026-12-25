import 'dart:async';

import 'package:flutter/material.dart';

import '../chat/file_kinds.dart';
import '../chat/file_viewers.dart';
import '../chat/image_gallery.dart';
import '../chat/media.dart';
import '../chat/transfer.dart';
import '../protocol.dart';
import '../settings/app_skin.dart';
import '../ui_common.dart';
import 'mentor_book.dart';
import 'mentor_models.dart';

typedef MentorAgentPackExporter =
    Future<void> Function(String fileName, String prettyJson, Json pack);

/// Shared Obsidian surface palette helper for Mentor 7.0 screens.
class MentorPalette {
  const MentorPalette({
    required this.bg,
    required this.panel,
    required this.card,
    required this.raised,
    required this.hairline,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.accentInk,
    required this.ok,
    required this.warn,
    required this.danger,
  });

  final Color bg;
  final Color panel;
  final Color card;
  final Color raised;
  final Color hairline;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color accentInk;
  final Color ok;
  final Color warn;
  final Color danger;

  factory MentorPalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final skin = theme.extension<SkinColors>();
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return MentorPalette(
      bg: skin?.app ?? scheme.surface,
      panel: skin?.panel ?? scheme.surfaceContainerLow,
      card: skin?.card ?? scheme.surfaceContainer,
      raised: skin?.raised ?? scheme.surfaceContainerHigh,
      hairline: skin?.hairline ?? scheme.outlineVariant,
      ink: skin?.ink ?? scheme.onSurface,
      muted: skin?.inkSecondary ?? scheme.onSurfaceVariant,
      accent: skin?.accent ?? scheme.primary,
      accentInk: skin?.accentInk ?? scheme.onPrimary,
      ok: dark ? const Color(0xff52d6a0) : const Color(0xff1c784e),
      warn: dark ? const Color(0xfff0b85b) : const Color(0xffb4690e),
      danger: skin?.danger ?? scheme.error,
    );
  }
}

/// Shared Quality Gate badge used on both the Mentor hub and Department Board.
class QualityGateBadge extends StatelessWidget {
  const QualityGateBadge({super.key, required this.gate, this.compact = false});

  final DepartmentQualityGateReport gate;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = MentorPalette.of(context);
    final Color tone;
    final IconData icon;
    final String label;
    if (gate.passed && !gate.hadAutoReturn) {
      tone = palette.ok;
      icon = Icons.verified_outlined;
      label = 'ОТК пройден';
    } else if (gate.passed && gate.hadAutoReturn) {
      tone = palette.ok;
      icon = Icons.verified_outlined;
      label = compact
          ? 'ОТК пройден (${gate.attempts}/${gate.maxAttempts})'
          : 'ОТК пройден после автовозврата (${gate.attempts}/${gate.maxAttempts})';
    } else if (gate.hadAutoReturn) {
      tone = palette.warn;
      icon = Icons.replay_rounded;
      label = 'Автовозврат ОТК (${gate.attempts}/${gate.maxAttempts})';
    } else {
      tone = palette.danger;
      icon = Icons.gpp_maybe_outlined;
      label = 'ОТК требует проверки';
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: tone),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tone,
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens an output file (image, video, HTML, or generic file) via `MentorBook`.
Future<void> openDepartmentOutputFile(
  BuildContext context,
  MentorBook book,
  String departmentId,
  DepartmentOutputFile file, {
  bool downloadOnly = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final kind = fileKindOf(file.name, file.mimeType);

  try {
    final downloaded = await book.downloadOutput(departmentId, file);
    if (downloadOnly) {
      final saved = await saveFileDownload(downloaded, name: file.name);
      if (saved != null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(saved)));
      }
      return;
    }

    Future<void> save() async {
      try {
        final saved = await saveFileDownload(downloaded, name: file.name);
        if (saved != null) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(saved)));
        }
      } catch (failure) {
        messenger.showSnackBar(
          SnackBar(content: Text('Не удалось сохранить: ${readable(failure)}')),
        );
      }
    }

    Future<void> share() async {
      try {
        await shareFileDownload(downloaded);
      } catch (_) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Не удалось поделиться файлом.')),
        );
      }
    }

    if (kind == FileKind.image) {
      final bytes = await downloaded.file.readAsBytes();
      final memoryFile = Download(bytes, file.name, file.mimeType);
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => ImageGalleryPage(
            images: [GalleryImage(file.name, () async => memoryFile)],
          ),
        ),
      );
      return;
    }

    if (kind == FileKind.video) {
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => VideoPlayerPage(
            file: downloaded.file,
            name: file.name,
            save: () => unawaited(save()),
            share: () => unawaited(share()),
            openElsewhere: () => unawaited(
              openWithApp(downloaded.file, file.mimeType),
            ),
          ),
        ),
      );
      return;
    }

    if (kind == FileKind.html) {
      final bytes = await downloaded.file.readAsBytes();
      final memoryFile = Download(bytes, file.name, file.mimeType);
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => HtmlPreviewPage(
            file: memoryFile,
            save: () => unawaited(save()),
            share: () => unawaited(share()),
          ),
        ),
      );
      return;
    }

    final opened = await openWithApp(downloaded.file, file.mimeType);
    if (!opened) {
      await share();
    }
  } catch (failure) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Не удалось открыть «${file.name}»: ${readable(failure)}'),
      ),
    );
  }
}

/// Multi-agent Department Project Board screen (Mentor 7.0).
///
/// Strictly follows the blind-test invariant: contains NO manual
/// «Соединить с ...» buttons between departments.
class MentorDepartmentPage extends StatefulWidget {
  const MentorDepartmentPage({
    super.key,
    required this.book,
    required this.departmentId,
    this.onExportAgentPack,
  });

  final MentorBook book;
  final String departmentId;

  /// Optional `.agentpack` export handler for tests.
  final MentorAgentPackExporter? onExportAgentPack;

  @override
  State<MentorDepartmentPage> createState() => _MentorDepartmentPageState();
}

class _MentorDepartmentPageState extends State<MentorDepartmentPage> {
  final _goalController = TextEditingController();
  bool _launching = false;
  String? _busyOutputKey;

  MentorBook get book => widget.book;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshAll());
  }

  Future<void> _refreshAll() => Future.wait([
    book.refreshDepartmentProjects(widget.departmentId),
    book.refreshDepartmentSkills(widget.departmentId),
  ]);

  Future<void> _exportAgentPack() async {
    if (book.exportingDepartmentId != null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final exported = await book.fetchDepartmentAgentPack(widget.departmentId);
      if (widget.onExportAgentPack case final custom?) {
        await custom(exported.fileName, exported.prettyJson, exported.pack);
        if (mounted) {
          notice(context, 'Пакет ${exported.fileName} готов к сохранению.');
        }
        return;
      }
      final file = await book.writeAgentPackTempFile(
        exported.fileName,
        exported.prettyJson,
      );
      if (!mounted) return;
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Сохранить в Загрузки'),
                subtitle: Text(exported.fileName),
                onTap: () => Navigator.of(sheet).pop('save'),
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Поделиться (.agentpack)'),
                subtitle: const Text('Отправить JSON-пакет без секретов'),
                onTap: () => Navigator.of(sheet).pop('share'),
              ),
            ],
          ),
        ),
      );
      if (choice == 'save') {
        final saved = await saveFileDownload(file, name: exported.fileName);
        if (saved != null) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(saved)));
        }
      } else if (choice == 'share') {
        await shareFileDownload(file);
      }
    } catch (failure) {
      if (mounted) {
        notice(
          context,
          'Не удалось экспортировать .agentpack: ${readable(failure)}',
        );
      }
    }
  }

  @override
  void dispose() {
    _goalController.dispose();
    super.dispose();
  }

  Future<void> _launchProject() async {
    final goal = _goalController.text.trim();
    if (goal.length < 4 || _launching) return;
    setState(() => _launching = true);
    try {
      await book.runDepartmentProject(widget.departmentId, goal);
      _goalController.clear();
      if (mounted) {
        notice(context, 'Проект запущен — прогресс обновляется автоматически.');
      }
    } catch (failure) {
      if (mounted) {
        notice(context, 'Не удалось запустить проект: ${readable(failure)}');
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Future<void> _openOutput(
    DepartmentOutputFile file, {
    bool downloadOnly = false,
  }) async {
    final key = '${file.relativePath}:${file.name}:$downloadOnly';
    if (_busyOutputKey != null) return;
    setState(() => _busyOutputKey = key);
    try {
      await openDepartmentOutputFile(
        context,
        book,
        widget.departmentId,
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
      final dept = book.departmentById(widget.departmentId);
      final skills = book.skillsForDepartment(widget.departmentId);
      final showDetails = !book.clientMode;
      final exporting = book.exportingDepartmentId == widget.departmentId;

      return Scaffold(
        backgroundColor: palette.bg,
        appBar: AppBar(
          backgroundColor: palette.bg,
          foregroundColor: palette.ink,
          title: Text(
            dept == null ? 'Отдел' : '${dept.icon} ${dept.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              key: const ValueKey('department-export-agentpack-button'),
              tooltip: 'Экспорт .agentpack',
              onPressed: (dept == null || exporting)
                  ? null
                  : () => unawaited(_exportAgentPack()),
              icon: exporting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.ios_share_rounded),
            ),
            IconButton(
              key: const ValueKey('department-details-toggle'),
              tooltip: showDetails ? 'Скрыть детали' : 'Показать детали',
              onPressed: () => unawaited(book.toggleDetails()),
              icon: Icon(
                showDetails
                    ? Icons.visibility_off_outlined
                    : Icons.tune_rounded,
              ),
            ),
            IconButton(
              tooltip: 'Что-то не так',
              onPressed: book.diagnosing
                  ? null
                  : () => unawaited(
                      book.diagnose(targetDepartmentId: widget.departmentId),
                    ),
              icon: const Icon(Icons.healing_outlined),
            ),
            IconButton(
              tooltip: 'Обновить',
              onPressed: () => unawaited(_refreshAll()),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: dept == null
            ? Center(
                child: Text(
                  'Отдел не найден.',
                  style: TextStyle(color: palette.muted),
                ),
              )
            : RefreshIndicator(
                onRefresh: _refreshAll,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  children: [
                    _DepartmentHeaderCard(
                      dept: dept,
                      palette: palette,
                      showDetails: showDetails,
                    ),
                    const SizedBox(height: 14),
                    _LaunchProjectCard(
                      controller: _goalController,
                      launching: _launching,
                      palette: palette,
                      onLaunch: _launchProject,
                    ),
                    if (skills.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _DepartmentSkillsCard(
                        skills: skills,
                        showDetails: showDetails,
                        palette: palette,
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'Доска проектов',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.muted,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (dept.latestProjects.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: palette.hairline),
                        ),
                        child: Text(
                          'Пока нет запущенных проектов. Опишите задачу выше — команда выполнит её по шагам и проверит через ОТК.',
                          style: TextStyle(color: palette.muted),
                        ),
                      )
                    else
                      for (final board in dept.latestProjects) ...[
                        _ProjectBoardCard(
                          book: book,
                          board: board,
                          palette: palette,
                          showDetails: showDetails,
                          busyOutputKey: _busyOutputKey,
                          onOpenOutput: _openOutput,
                        ),
                        const SizedBox(height: 14),
                      ],
                  ],
                ),
              ),
      );
    },
  );
}

class _DepartmentHeaderCard extends StatelessWidget {
  const _DepartmentHeaderCard({
    required this.dept,
    required this.palette,
    required this.showDetails,
  });

  final MentorDepartmentSummary dept;
  final MentorPalette palette;
  final bool showDetails;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.raised,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.hairline),
                ),
                child: Text(dept.icon, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dept.name,
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: palette.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Команда: ${dept.specialistsCount} агент(ов)',
                      style: TextStyle(color: palette.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (dept.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              dept.description,
              style: TextStyle(color: palette.muted, height: 1.4),
            ),
          ],
          if (showDetails && dept.roles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: palette.hairline, height: 1),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final role in dept.roles)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.raised,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.hairline),
                    ),
                    child: Text(
                      role.botName != null && role.botName!.isNotEmpty
                          ? '${role.roleTitle} · ${role.botName}'
                          : role.roleTitle,
                      style: TextStyle(color: palette.ink, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LaunchProjectCard extends StatelessWidget {
  const _LaunchProjectCard({
    required this.controller,
    required this.launching,
    required this.palette,
    required this.onLaunch,
  });

  final TextEditingController controller;
  final bool launching;
  final MentorPalette palette;
  final VoidCallback onLaunch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onLaunch(),
            style: TextStyle(color: palette.ink),
            decoration: InputDecoration(
              hintText: 'Опишите задачу для отдела…',
              hintStyle: TextStyle(color: palette.muted),
              filled: true,
              fillColor: palette.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: palette.hairline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: palette.hairline),
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: launching ? null : onLaunch,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.accentInk,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: launching
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.accentInk,
                    ),
                  )
                : const Icon(Icons.play_arrow_rounded, size: 20),
            label: Text(launching ? 'Запускаю…' : 'Запустить проект'),
          ),
        ],
      ),
    );
  }
}

class _DepartmentSkillsCard extends StatelessWidget {
  const _DepartmentSkillsCard({
    required this.skills,
    required this.showDetails,
    required this.palette,
  });

  final List<MentorSkillEntry> skills;
  final bool showDetails;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('department-skills-card'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_fix_high_rounded, size: 17, color: palette.ok),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Выученные навыки отдела',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.ok.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${skills.length}',
                  style: TextStyle(
                    color: palette.ok,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < skills.take(6).length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: 8),
              Divider(color: palette.hairline, height: 1),
              const SizedBox(height: 8),
            ],
            _buildSkillRow(skills[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildSkillRow(MentorSkillEntry skill) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                skill.title,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.hairline),
              ),
              child: Text(
                '★ ${skill.rating.toStringAsFixed(1)} · ×${skill.usesCount}',
                style: TextStyle(
                  color: palette.ok,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (skill.triggerKeywords.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              for (final tag in skill.triggerKeywords.take(4))
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(color: palette.muted, fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
        if (showDetails) ...[
          if (skill.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              skill.description,
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
          ],
          if (skill.steps.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final step in skill.steps.take(3))
              Text(
                '• $step',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 11.5),
              ),
          ],
          if (skill.verificationRule.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Проверка ОТК: ${skill.verificationRule}',
              style: TextStyle(color: palette.ok, fontSize: 11.5),
            ),
          ],
        ],
      ],
    );
  }
}

class _ProjectBoardCard extends StatelessWidget {
  const _ProjectBoardCard({
    required this.book,
    required this.board,
    required this.palette,
    required this.showDetails,
    required this.busyOutputKey,
    required this.onOpenOutput,
  });

  final MentorBook book;
  final DepartmentProjectBoard board;
  final MentorPalette palette;
  final bool showDetails;
  final String? busyOutputKey;
  final Future<void> Function(DepartmentOutputFile file, {bool downloadOnly})
  onOpenOutput;

  @override
  Widget build(BuildContext context) {
    final progress = board.progress;
    final statusColor = board.isCompleted
        ? palette.ok
        : board.isFailed
        ? palette.danger
        : palette.warn;
    final statusLabel = switch (board.status) {
      'running' => 'В работе',
      'completed' => 'Готово',
      'failed' => 'Ошибка',
      'awaiting_approval' => 'Ждёт подтверждения',
      _ => 'Оценка',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  board.title.isNotEmpty ? board.title : board.goal,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: palette.ink),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (board.qualityGate case final gate?) ...[
            const SizedBox(height: 10),
            QualityGateBadge(gate: gate),
            if (gate.summary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                gate.summary,
                style: TextStyle(color: palette.muted, fontSize: 13),
              ),
            ],
            if (showDetails && gate.defects.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final defect in gate.defects.take(4))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '• $defect',
                    style: TextStyle(color: palette.warn, fontSize: 12.5),
                  ),
                ),
            ],
          ],
          if (progress != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    progress.currentStep.isNotEmpty
                        ? progress.currentStep
                        : 'Выполнение шагов',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.muted, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${progress.percent}%',
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress.percent / 100,
                minHeight: 6,
                backgroundColor: palette.raised,
                color: board.isFailed ? palette.danger : palette.ok,
              ),
            ),
            if (progress.steps.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final step in progress.steps)
                _ProgressStepRow(
                  step: step,
                  palette: palette,
                  showDetails: showDetails,
                ),
            ],
          ],
          if (board.orderedTasks.isNotEmpty) ...[
            const SizedBox(height: 12),
            _DagKanbanChain(
              projectId: board.projectId,
              tasks: board.orderedTasks,
              dag: board.dag,
              showDetails: showDetails,
              palette: palette,
            ),
          ],
          if (board.evolvedSkillIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: palette.ok.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: palette.ok.withValues(alpha: 0.3)),
              ),
              child: Text(
                '★ Выучено навыков: ${board.evolvedSkillIds.length}',
                style: TextStyle(
                  color: palette.ok,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (board.error case final err? when err.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: palette.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                err,
                style: TextStyle(color: palette.danger, fontSize: 13),
              ),
            ),
          ],
          if (board.finalSummary.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              board.finalSummary,
              style: TextStyle(color: palette.ink, height: 1.4),
            ),
          ],
          if (board.outputFiles.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(color: palette.hairline, height: 1),
            const SizedBox(height: 10),
            Text(
              'Готовые файлы (${board.outputFiles.length})',
              style: TextStyle(
                color: palette.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            for (final file in board.outputFiles) ...[
              _OutputFileTile(
                file: file,
                palette: palette,
                busyOpen:
                    busyOutputKey == '${file.relativePath}:${file.name}:false',
                busySave:
                    busyOutputKey == '${file.relativePath}:${file.name}:true',
                onOpen: () => unawaited(onOpenOutput(file)),
                onDownload: () =>
                    unawaited(onOpenOutput(file, downloadOnly: true)),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (showDetails) ...[
            const SizedBox(height: 12),
            Divider(color: palette.hairline, height: 1),
            const SizedBox(height: 10),
            _ProjectAuditSection(
              book: book,
              board: board,
              palette: palette,
            ),
          ],
        ],
      ),
    );
  }
}

class _DagKanbanChain extends StatelessWidget {
  const _DagKanbanChain({
    required this.projectId,
    required this.tasks,
    required this.dag,
    required this.showDetails,
    required this.palette,
  });

  final String projectId;
  final List<DepartmentTaskItem> tasks;
  final DepartmentDagSummary? dag;
  final bool showDetails;
  final MentorPalette palette;

  (String, Color) _columnBadge(String col) => switch (col) {
    'done' => ('Готово', palette.ok),
    'review' => ('На ОТК', palette.warn),
    'doing' => ('В работе', palette.warn),
    'failed' => ('Ошибка', palette.danger),
    'todo' => ('К запуску', palette.muted),
    _ => ('В очереди', palette.muted),
  };

  @override
  Widget build(BuildContext context) {
    final roleById = {
      for (final task in tasks)
        task.id: task.roleTitle.isNotEmpty ? task.roleTitle : task.botName,
    };
    final doneCount =
        dag?.completedNodes ?? tasks.where((t) => t.status == 'done').length;
    final totalCount = dag?.totalNodes ?? tasks.length;
    final chained = dag?.chainedTransitions ?? 0;

    return Container(
      key: ValueKey('department-dag-chain-$projectId'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_tree_outlined, size: 15, color: palette.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Цепочка задач (DAG)',
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                chained > 0
                    ? '$doneCount/$totalCount готово · передач: $chained'
                    : '$doneCount/$totalCount готово',
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < tasks.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _buildTaskNode(tasks[i], roleById),
          ],
        ],
      ),
    );
  }

  Widget _buildTaskNode(
    DepartmentTaskItem task,
    Map<String, String> roleById,
  ) {
    final (colLabel, colTone) = _columnBadge(task.kanbanColumn);
    final depLabels = [
      for (final depId in task.dependsOn) roleById[depId] ?? depId,
    ];
    final nextLabel = task.nextTask != null && task.nextTask!.isNotEmpty
        ? (roleById[task.nextTask!] ?? task.nextTask!)
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.roleTitle.isNotEmpty ? task.roleTitle : task.botName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colTone.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  colLabel,
                  style: TextStyle(
                    color: colTone,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (depLabels.isNotEmpty || nextLabel != null) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (depLabels.isNotEmpty)
                  Text(
                    'После: ${depLabels.join(', ')}',
                    style: TextStyle(color: palette.muted, fontSize: 11.5),
                  ),
                if (nextLabel != null)
                  Text(
                    '→ $nextLabel',
                    style: TextStyle(
                      color: palette.ok,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
          if (showDetails) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _MiniTag(text: 'T${task.tierUsed}', palette: palette),
                if (task.harnessId != null && task.harnessId!.isNotEmpty)
                  _MiniTag(text: task.harnessId!, palette: palette),
                if (task.attempts > 1)
                  _MiniTag(
                    text: 'попыток: ${task.attempts}',
                    palette: palette,
                  ),
                if (task.appliedSkills.isNotEmpty)
                  _MiniTag(
                    text: 'навыков: ${task.appliedSkills.length}',
                    palette: palette,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.palette});

  final String text;
  final MentorPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.raised,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(color: palette.muted, fontSize: 10.5),
      ),
    );
  }
}

class _ProjectAuditSection extends StatefulWidget {
  const _ProjectAuditSection({
    required this.book,
    required this.board,
    required this.palette,
  });

  final MentorBook book;
  final DepartmentProjectBoard board;
  final MentorPalette palette;

  @override
  State<_ProjectAuditSection> createState() => _ProjectAuditSectionState();
}

class _ProjectAuditSectionState extends State<_ProjectAuditSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cached = widget.book.auditForProject(
        widget.board.departmentId,
        widget.board.projectId,
      );
      if (cached == null &&
          !widget.book.isLoadingAudit(
            widget.board.departmentId,
            widget.board.projectId,
          )) {
        unawaited(
          widget.book.refreshProjectAudit(
            widget.board.departmentId,
            widget.board.projectId,
          ),
        );
      }
    });
  }

  String _actionLabel(String action) => switch (action) {
    'project_started' => 'Старт',
    'task_started' => 'Задача',
    'task_completed' => 'Готово',
    'task_failed' => 'Сбой задачи',
    'task_chained' => 'Цепочка',
    'harness_executed' => 'Харнесс',
    'quality_gate_return' => 'Возврат ОТК',
    'quality_gate_passed' => 'ОТК пройден',
    'quality_gate_failed' => 'ОТК провален',
    'skill_applied' => 'Навык',
    'skill_evolved' => 'Новый навык',
    'policy_decision' => 'Политика',
    'output_created' => 'Файл',
    'project_completed' => 'Завершён',
    'project_failed' => 'Провал',
    _ => action,
  };

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final fetched = widget.book.auditForProject(
      widget.board.departmentId,
      widget.board.projectId,
    );
    final loading = widget.book.isLoadingAudit(
      widget.board.departmentId,
      widget.board.projectId,
    );
    final entries = fetched != null && fetched.auditLog.isNotEmpty
        ? fetched.auditLog
        : widget.board.auditLog;

    return Container(
      key: ValueKey('department-audit-log-${widget.board.projectId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Журнал аудита (${entries.length})',
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey(
                  'department-audit-refresh-${widget.board.projectId}',
                ),
                tooltip: 'Обновить аудит',
                visualDensity: VisualDensity.compact,
                onPressed: loading
                    ? null
                    : () => unawaited(
                        widget.book.refreshProjectAudit(
                          widget.board.departmentId,
                          widget.board.projectId,
                        ),
                      ),
                icon: loading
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
          if (loading && entries.isEmpty)
            Text(
              'Загружаю журнал аудита…',
              style: TextStyle(color: palette.muted, fontSize: 12),
            )
          else if (entries.isEmpty)
            Text(
              'Записей аудита пока нет.',
              style: TextStyle(color: palette.muted, fontSize: 12),
            )
          else
            for (final entry in entries.take(10))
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
                        color: palette.raised,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _actionLabel(entry.action),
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
                            entry.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: palette.ink, fontSize: 12),
                          ),
                          Text(
                            [
                              if (entry.actor.isNotEmpty) entry.actor,
                              if (entry.tier != null) 'T${entry.tier}',
                              if (entry.harnessId != null &&
                                  entry.harnessId!.isNotEmpty)
                                entry.harnessId!,
                            ].join(' · '),
                            style: TextStyle(
                              color: palette.muted,
                              fontSize: 11,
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
}

class _ProgressStepRow extends StatelessWidget {
  const _ProgressStepRow({
    required this.step,
    required this.palette,
    required this.showDetails,
  });

  final DepartmentProjectProgressStep step;
  final MentorPalette palette;
  final bool showDetails;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (step.status) {
      'done' => (Icons.check_circle_rounded, palette.ok),
      'running' => (Icons.autorenew_rounded, palette.warn),
      'escalated' => (Icons.trending_up_rounded, palette.warn),
      'failed' => (Icons.error_outline_rounded, palette.danger),
      _ => (Icons.radio_button_unchecked_rounded, palette.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        step.label.isNotEmpty ? step.label : step.agentName,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (showDetails &&
                        step.tier != null &&
                        step.tier!.isNotEmpty)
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
                          step.tier!,
                          style: TextStyle(color: palette.muted, fontSize: 11),
                        ),
                      ),
                  ],
                ),
                if (step.summary != null && step.summary!.isNotEmpty)
                  Text(
                    step.summary!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OutputFileTile extends StatelessWidget {
  const _OutputFileTile({
    required this.file,
    required this.palette,
    required this.busyOpen,
    required this.busySave,
    required this.onOpen,
    required this.onDownload,
  });

  final DepartmentOutputFile file;
  final MentorPalette palette;
  final bool busyOpen;
  final bool busySave;
  final VoidCallback onOpen;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final kind = fileKindOf(file.name, file.mimeType);
    final ext = fileExtension(file.name);
    return Material(
      color: palette.raised,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              FileBadge(kind: kind, extension: ext, busy: busyOpen),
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
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${kind.label} · ${formatFileSize(file.size)}',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Скачать',
                onPressed: busySave ? null : onDownload,
                icon: busySave
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.download_rounded, color: palette.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
