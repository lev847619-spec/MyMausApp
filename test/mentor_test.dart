import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymausbot/features/mentor_book.dart';
import 'package:mymausbot/features/mentor_department_page.dart';
import 'package:mymausbot/features/mentor_models.dart';
import 'package:mymausbot/features/mentor_page.dart';
import 'package:mymausbot/protocol.dart';
import 'package:mymausbot/settings/app_skin.dart';
import 'package:mymausbot/workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';

Json _sampleOverview({List<Json> attentionQueue = const []}) => {
  'mentorVersion': '7.0',
  'skillsCount': 2,
  'attentionCount': attentionQueue.length,
  'attentionQueue': attentionQueue,
  'threads': [
    {
      'id': 'factory',
      'kind': 'factory',
      'title': 'Фабрика 7.0',
      'openIncidentsCount': 0,
      'messageCount': 1,
      'messages': [],
    },
    {
      'id': 'bot:editor',
      'kind': 'bot',
      'title': 'Монтажёр',
      'subtitle': 'Видео и обложки',
      'targetId': 'bot-editor',
      'openIncidentsCount': 0,
      'messageCount': 4,
      'messages': [],
    },
    {
      'id': 'bot:study',
      'kind': 'bot',
      'title': 'Мой бот',
      'targetId': 'study_telegram_agent',
      'openIncidentsCount': 0,
      'messageCount': 2,
      'messages': [],
    },
  ],
  'excludedBots': [
    {
      'id': 'study_telegram_agent',
      'name': 'Мой бот',
      'reason': 'Учебный бот защищён от автоправок.',
    },
  ],
  'tierStatus': {
    'checkedAt': '2026-12-25T00:00:00Z',
    'goModelOnline': true,
    'availableRoutes': ['fast-chat', 'deep-reason', 'code-pro'],
    'tiers': [
      {
        'tier': 1,
        'id': 'free_pool',
        'label': 'Free Pool',
        'status': 'ready',
        'summary': 'Бесплатные модели готовы',
        'routes': ['fast-chat', 'deep-reason'],
        'slots': [
          {
            'id': 'builtin',
            'label': 'Builtin',
            'status': 'ready',
            'hint': 'Встроенный адаптер',
            'tier': 1,
            'available': true,
          },
        ],
      },
      {
        'tier': 3,
        'id': 'coding_slots',
        'label': 'Coding Agent Slots',
        'status': 'ready',
        'summary': 'Pi готов, OpenCode opt-in',
        'slots': [
          {
            'id': 'pi',
            'label': 'Pi',
            'status': 'ready',
            'hint': 'Локальный CLI Pi',
            'tier': 3,
            'available': true,
            'model': 'pi-coding-agent',
          },
          {
            'id': 'opencode',
            'label': 'OpenCode opt-in',
            'status': 'standby_slot',
            'hint': 'Включается через MENTOR_ENABLE_OPENCODE=1',
            'tier': 3,
            'available': false,
            'optIn': true,
          },
        ],
      },
    ],
  },
  'incidents': [],
  'openIncidentsCount': 0,
  'memorySummary': {
    'learningsCount': 12,
    'mistakesCount': 4,
    'recentLearnings': [
      {
        'id': 'mem-1',
        'kind': 'learning',
        'scope': 'global',
        'title': 'Чистый рендер FFmpeg',
        'rule': 'Всегда проверять размер итогового MP4 в outputs/.',
        'source': 'quality_gate',
        'tags': ['video'],
        'hits': 3,
      },
    ],
    'recentMistakes': [
      {
        'id': 'mem-2',
        'kind': 'mistake',
        'scope': 'department',
        'title': 'Пустой артефакт',
        'rule': 'Не завершать проект без файла в outputs/.',
        'source': 'quality_gate',
        'tags': ['outputs'],
        'hits': 2,
      },
    ],
  },
  'updatedAt': '2026-12-25T00:00:00Z',
};

Json _sampleDepartments() => {
  'departments': [
    {
      'id': 'dept-video',
      'name': 'Видео-студия',
      'description': 'Сборка роликов и обложек',
      'icon': '🎬',
      'orchestratorBotId': 'bot-lead',
      'memberBotIds': ['bot-lead', 'bot-editor', 'bot-qa'],
      'roles': [
        {
          'botId': 'bot-editor',
          'roleTitle': 'Монтажёр',
          'responsibility': 'Собирает видео',
          'botName': 'Редактор',
        },
      ],
      'linkedDepartmentIds': [],
      'maxRounds': 3,
      'createdAt': '2026-12-20T00:00:00Z',
      'updatedAt': '2026-12-25T00:00:00Z',
      'latestProjects': [
        {
          'projectId': 'proj-1',
          'departmentId': 'dept-video',
          'title': 'Промо-ролик Няньки 7.0',
          'goal': 'Собрать промо-ролик и обложку',
          'complexity': 'medium',
          'estimatedTime': '3 мин',
          'confidence': 0.92,
          'status': 'completed',
          'roundsExecuted': 2,
          'maxRounds': 3,
          'finalSummary': 'Ролик и обложка готовы и проверены ОТК.',
          'bossCallsCount': 0,
          'tasks': [
            {
              'id': 'task-1',
              'botId': 'bot-writer',
              'botName': 'Автор',
              'roleTitle': 'Сценарист',
              'task': 'Написать сценарий ролика',
              'status': 'done',
              'output': 'Сценарий готов',
              'confidence': 0.95,
              'routeOrModel': 'fast-chat',
              'tierUsed': 1,
              'dependsOn': <String>[],
              'nextTask': 'task-2',
              'kanbanColumn': 'done',
              'attempts': 1,
              'maxRetries': 2,
              'harnessId': 'builtin',
            },
            {
              'id': 'task-2',
              'botId': 'bot-editor',
              'botName': 'Редактор',
              'roleTitle': 'Монтажёр',
              'task': 'Собрать видео и обложку',
              'status': 'done',
              'output': 'promo.mp4 и cover.png готовы',
              'confidence': 0.94,
              'routeOrModel': 'pi-coding-agent',
              'tierUsed': 3,
              'dependsOn': ['task-1'],
              'kanbanColumn': 'done',
              'attempts': 2,
              'maxRetries': 2,
              'appliedSkills': ['skl-video-1'],
              'harnessId': 'pi',
            },
          ],
          'dag': {
            'totalNodes': 2,
            'completedNodes': 2,
            'failedNodes': 0,
            'chainedTransitions': 1,
            'executionOrder': ['task-1', 'task-2'],
            'hasCycles': false,
            'aggregatePercent': 100,
          },
          'evolvedSkillIds': ['skl-video-1'],
          'progress': {
            'percent': 100,
            'currentStep': 'ОТК подтвердил качество',
            'activeTier': 'Tier 3 · Pi',
            'startedAt': '2026-12-25T00:00:00Z',
            'updatedAt': '2026-12-25T00:03:00Z',
            'steps': [
              {
                'id': 's1',
                'role': 'Монтажёр',
                'agentName': 'Редактор',
                'label': 'Монтаж видео',
                'status': 'done',
                'tier': 'Tier 3',
                'summary': 'Собран promo.mp4',
              },
              {
                'id': 's2',
                'role': 'ОТК',
                'agentName': 'Контроль',
                'label': 'Проверка Quality Gate',
                'status': 'done',
                'tier': 'Tier 2',
                'summary': 'Файлы на месте',
              },
            ],
          },
          'qualityGate': {
            'passed': true,
            'attempts': 2,
            'maxAttempts': 3,
            'returnedRoles': ['Монтажёр'],
            'defects': [],
            'summary': 'После автовозврата ОТК принял итоговые файлы.',
          },
          'outputFiles': [
            {
              'name': 'promo.mp4',
              'size': 2097152,
              'path': '/tmp/promo.mp4',
              'relativePath': 'promo.mp4',
              'url': '/api/mentor/departments/dept-video/outputs/promo.mp4',
              'mimeType': 'video/mp4',
            },
            {
              'name': 'cover.png',
              'size': 153600,
              'path': '/tmp/cover.png',
              'relativePath': 'cover.png',
              'url': '/api/mentor/departments/dept-video/outputs/cover.png',
              'mimeType': 'image/png',
            },
          ],
          'createdAt': '2026-12-25T00:00:00Z',
          'updatedAt': '2026-12-25T00:03:00Z',
        },
      ],
    },
  ],
};

Json _sampleMemory() => _sampleOverview()['memorySummary'] as Json;

Json _sampleSkills() => {
  'totalCount': 2,
  'skills': [
    {
      'id': 'skl-video-1',
      'schemaVersion': 1,
      'departmentId': 'dept-video',
      'domain': 'video',
      'role': 'Монтажёр',
      'title': 'Чистый экспорт MP4 через FFmpeg',
      'description': 'Проверенный пайплайн сборки ролика с проверкой outputs/.',
      'triggerKeywords': ['ffmpeg', 'mp4', 'promo'],
      'steps': [
        'Собрать видеодорожку с кодеком h264',
        'Проверить размер итогового файла в outputs/',
      ],
      'verificationRule': 'Файл promo.mp4 непустой и проходит Quality Gate.',
      'qualityScore': 95,
      'rating': 4.8,
      'usesCount': 3,
      'successCount': 3,
      'createdAt': '2026-12-25T00:00:00Z',
      'updatedAt': '2026-12-25T00:05:00Z',
    },
    {
      'id': 'skl-global-1',
      'schemaVersion': 1,
      'title': 'Проверка артефактов перед сдачей',
      'description': 'Общее правило проверки файлов.',
      'triggerKeywords': ['outputs', 'qa'],
      'steps': ['Проверить существование файлов'],
      'verificationRule': 'Все заявленные файлы присутствуют.',
      'qualityScore': 92,
      'rating': 4.5,
      'usesCount': 5,
      'successCount': 5,
      'createdAt': '2026-12-25T00:00:00Z',
      'updatedAt': '2026-12-25T00:05:00Z',
    },
  ],
};

Json _sampleEvents() => {
  'events': [
    {
      'id': 'evt-1',
      'timestamp': '2026-12-25T00:01:00Z',
      'kind': 'dag.chained',
      'source': 'dag',
      'departmentId': 'dept-video',
      'projectId': 'proj-1',
      'summary': 'Сценарист передал задачу по цепочке → Монтажёр',
    },
    {
      'id': 'evt-2',
      'timestamp': '2026-12-25T00:02:00Z',
      'kind': 'harness.done',
      'source': 'pi',
      'departmentId': 'dept-video',
      'projectId': 'proj-1',
      'tier': 3,
      'summary': 'Редактор завершил сборку promo.mp4 в песочнице Pi',
    },
    {
      'id': 'evt-3',
      'timestamp': '2026-12-25T00:03:00Z',
      'kind': 'skill.evolved',
      'source': 'skills',
      'departmentId': 'dept-video',
      'projectId': 'proj-1',
      'summary': 'Выучен новый навык отдела: Чистый экспорт MP4 через FFmpeg',
    },
  ],
};

Json _sampleAudit() => {
  'projectId': 'proj-1',
  'departmentId': 'dept-video',
  'auditLog': [
    {
      'id': 'aud-1',
      'timestamp': '2026-12-25T00:01:00Z',
      'actor': 'DAG-оркестратор',
      'action': 'task_chained',
      'taskId': 'task-2',
      'summary': 'Автоматическая передача: Сценарист → Монтажёр',
    },
    {
      'id': 'aud-2',
      'timestamp': '2026-12-25T00:02:00Z',
      'actor': 'Редактор',
      'action': 'harness_executed',
      'taskId': 'task-2',
      'tier': 3,
      'harnessId': 'pi',
      'summary': 'Собран promo.mp4 через Pi Tier 3',
    },
    {
      'id': 'aud-3',
      'timestamp': '2026-12-25T00:03:00Z',
      'actor': 'ОТК',
      'action': 'quality_gate_passed',
      'summary': 'Quality Gate пройден, выучен навык отдела.',
    },
  ],
  'dag': {
    'totalNodes': 2,
    'completedNodes': 2,
    'failedNodes': 0,
    'chainedTransitions': 1,
    'executionOrder': ['task-1', 'task-2'],
    'hasCycles': false,
    'aggregatePercent': 100,
  },
};

Json _sampleAgentPack() => {
  'format': 'openmausbot.agentpack',
  'schemaVersion': 1,
  'exportedAt': '2026-12-25T00:10:00Z',
  'exportedBy': 'mentor-7.0',
  'department': {
    'name': 'Дизайн-студия',
    'description': 'Баннеры и визуал',
    'icon': '🎨',
    'maxRounds': 2,
    'orchestrator': {'name': 'Лид дизайна', 'model': 'fast-chat'},
    'roles': [
      {
        'roleTitle': 'Дизайнер',
        'responsibility': 'Готовит обложки',
        'bot': {'name': 'Художник', 'model': 'vision-chat'},
      },
    ],
  },
  'skills': [
    {
      'title': 'Контрастная типографика',
      'description': 'Проверять читаемость текста на обложке',
      'triggerKeywords': ['обложка', 'дизайн'],
      'steps': ['Проверить контраст заголовка'],
      'verificationRule': 'Текст читается на мобильном экране.',
      'rating': 4.7,
    },
  ],
  'metadata': {'sanitized': true, 'containsSecrets': false},
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('parses Mentor 7.0 models and excludes protected homework bot', () {
    final overview = MentorOverview.fromJson(
      _sampleOverview(
        attentionQueue: [
          {
            'id': 'pending:act-9',
            'kind': 'pending_action',
            'priority': 'high',
            'title': 'Подтвердить перезапуск',
            'description': 'Перезапустит сборку ролика.',
            'pendingActionId': 'act-9',
            'departmentId': 'dept-video',
            'actionLabel': 'Подтвердить в 1 клик',
            'createdAt': '2026-12-25T00:05:00Z',
          },
          {
            'id': 'incident:study-1',
            'kind': 'incident',
            'priority': 'high',
            'title': 'Сбой: Мой бот',
            'description': 'Не должен отображаться.',
            'botId': 'study_telegram_agent',
            'incidentId': 'study-1',
            'actionLabel': 'Починить',
            'createdAt': '2026-12-25T00:05:00Z',
          },
        ],
      ),
    );
    expect(overview.mentorVersion, '7.0');
    expect(overview.skillsCount, 2);
    expect(overview.tierStatus.goModelOnline, isTrue);
    expect(overview.memorySummary?.learningsCount, 12);
    expect(overview.memorySummary?.mistakesCount, 4);
    expect(overview.botThreads.map((t) => t.targetId), ['bot-editor']);
    expect(overview.attentionQueue.map((a) => a.id), ['pending:act-9']);
    expect(
      isProtectedStudyBot(id: 'study_telegram_agent', name: 'Мой бот'),
      isTrue,
    );

    final depts = [
      for (final item in objects(_sampleDepartments()['departments']))
        MentorDepartmentSummary.fromJson(item),
    ];
    final board = depts.single.latestProject!;
    expect(board.qualityGate?.passed, isTrue);
    expect(board.qualityGate?.hadAutoReturn, isTrue);
    expect(board.outputFiles.length, 2);
    expect(board.dag?.totalNodes, 2);
    expect(board.dag?.chainedTransitions, 1);
    expect(board.orderedTasks.map((t) => t.id), ['task-1', 'task-2']);
    expect(board.orderedTasks.first.nextTask, 'task-2');
    expect(board.orderedTasks.last.dependsOn, ['task-1']);
    expect(board.orderedTasks.last.harnessId, 'pi');

    final audit = DepartmentProjectAuditData.fromJson(_sampleAudit());
    expect(audit.auditLog.length, 3);
    expect(audit.dag?.aggregatePercent, 100);

    final events = [
      for (final ev in objects(_sampleEvents()['events']))
        MentorBusEvent.fromJson(ev),
    ];
    expect(events.length, 3);
    expect(events[1].tier, 3);

    final skills = [
      for (final sk in objects(_sampleSkills()['skills']))
        MentorSkillEntry.fromJson(sk),
    ];
    expect(skills.first.rating, 4.8);
    expect(skills.first.triggerKeywords, contains('ffmpeg'));
  });

  testWidgets(
    'defaults to Client Mode and toggles Engineering View with slots & memory',
    (tester) async {
      final calls = <String>[];
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          calls.add('$method $path');
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          return const {};
        },
      );
      addTearDown(book.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorPage(store: store, book: book),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Нянька 7.0'), findsOneWidget);
      expect(find.text('Система готова'), findsOneWidget);
      expect(find.text('Что-то не так'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mentor-attention-queue-card')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('mentor-engineering-panel')), findsNothing);
      expect(find.text('OpenCode opt-in'), findsNothing);
      expect(find.textContaining('Соединить'), findsNothing);

      await tester.tap(find.text('Показать детали'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('mentor-engineering-panel')),
        findsOneWidget,
      );
      expect(find.text('GoModel'), findsOneWidget);
      expect(find.text('Builtin'), findsOneWidget);
      expect(find.text('Pi'), findsOneWidget);
      expect(find.text('OpenCode opt-in'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(calls, contains('GET /api/mentor/supervisor/memory'));
    },
  );

  testWidgets(
    'Что-то не так runs diagnose and confirms pending action in 1 click',
    (tester) async {
      final recorded = <(String, String, Json?)>[];
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          recorded.add((method, path, body));
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/supervisor/diagnose') {
            return {
              'ok': true,
              'report': {
                'checkedAt': '2026-12-25T00:05:00Z',
                'rootCauseCode': 'department_project_failed',
                'plainTitle': 'Проект отдела остановился на рендере',
                'plainExplanation':
                    'Нашла причину сбоя и подготовила безопасный перезапуск.',
                'findings': [
                  {
                    'code': 'ffmpeg_timeout',
                    'severity': 'warning',
                    'title': 'Таймаут рендера',
                    'plainSummary': 'Ролик не успел дорендериться с первого раза.',
                  },
                ],
                'autoFixed': false,
                'goModelOnline': true,
                'memoryHits': 1,
                'pendingAction': {
                  'id': 'act-1',
                  'kind': 'retry_department_project',
                  'label': 'Перезапустить проект отдела',
                  'description': 'Повторно запустит проект с учётом памяти ошибок.',
                  'risk': {
                    'level': 'confirm',
                    'autoExecute': false,
                    'label': 'Нужно подтверждение',
                    'reason': 'Запустит новую сборку файлов',
                    'reversible': true,
                  },
                  'targetDepartmentId': 'dept-video',
                  'projectGoal': 'Собрать промо-ролик и обложку',
                },
              },
            };
          }
          if (path == '/api/mentor/supervisor/confirm-action') {
            return {
              'ok': true,
              'action': {'id': 'act-1', 'status': 'executed'},
              'message': 'Проект успешно перезапущен.',
              'projectId': 'proj-2',
            };
          }
          return const {};
        },
      );
      addTearDown(book.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorPage(store: store, book: book),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('mentor-diagnose-button')));
      await tester.pumpAndSettle();

      expect(
        recorded.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == '/api/mentor/supervisor/diagnose' &&
              r.$3?['autoFix'] == true,
        ),
        isTrue,
      );
      expect(find.text('Проект отдела остановился на рендере'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mentor-confirm-action-card')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('mentor-confirm-action-button')),
      );
      await tester.tap(
        find.byKey(const ValueKey('mentor-confirm-action-button')),
      );
      await tester.pumpAndSettle();

      expect(
        recorded.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == '/api/mentor/supervisor/confirm-action' &&
              r.$3?['actionId'] == 'act-1',
        ),
        isTrue,
      );
      expect(find.text('Проект успешно перезапущен.'), findsWidgets);
    },
  );

  testWidgets(
    'Department board shows live progress, Quality Gate badge, outputs and no connect button',
    (tester) async {
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/departments/dept-video/projects') {
            final dept = (_sampleDepartments()['departments'] as List).first;
            return {
              'department': dept,
              'projects': (dept as Json)['latestProjects'],
            };
          }
          return const {};
        },
      );
      addTearDown(book.dispose);
      await book.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorDepartmentPage(book: book, departmentId: 'dept-video'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Видео-студия'), findsOneWidget);
      expect(find.text('Промо-ролик Няньки 7.0'), findsOneWidget);
      expect(find.textContaining('ОТК пройден'), findsOneWidget);
      expect(find.text('Монтаж видео'), findsOneWidget);
      expect(find.text('promo.mp4'), findsOneWidget);
      expect(find.text('cover.png'), findsOneWidget);
      expect(find.textContaining('Соединить'), findsNothing);
    },
  );

  testWidgets(
    'Attention Queue renders in Client Mode, confirms in 1 click, and dismisses via API',
    (tester) async {
      final recorded = <(String, String, Json?)>[];
      final store = Workspace();
      addTearDown(store.dispose);

      final attentionItems = <Json>[
        {
          'id': 'pending:act-7',
          'kind': 'pending_action',
          'priority': 'high',
          'title': 'Подтвердить пересборку ролика',
          'description': 'Перезапустит сборку с новым пресетом.',
          'pendingActionId': 'act-7',
          'departmentId': 'dept-video',
          'actionLabel': 'Подтвердить в 1 клик',
          'risk': {
            'level': 'confirm',
            'autoExecute': false,
            'label': 'Нужно подтверждение',
            'reason': 'Обновит выходные файлы',
            'reversible': true,
          },
          'createdAt': '2026-12-25T00:05:00Z',
        },
        {
          'id': 'project:dept-video:proj-1',
          'kind': 'quality_gate_escalation',
          'priority': 'medium',
          'title': '🎬 Видео-студия: Промо-ролик Няньки 7.0',
          'description': 'ОТК попросил ручную проверку обложки.',
          'departmentId': 'dept-video',
          'projectId': 'proj-1',
          'actionLabel': 'Открыть Доску',
          'createdAt': '2026-12-25T00:04:00Z',
        },
      ];

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          recorded.add((method, path, body));
          if (path == '/api/mentor/supervisor/overview') {
            return _sampleOverview(attentionQueue: attentionItems);
          }
          if (path == '/api/mentor/supervisor/attention') {
            return {
              'items': attentionItems,
              'count': attentionItems.length,
              'updatedAt': '2026-12-25T00:05:00Z',
            };
          }
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/skills') return _sampleSkills();
          if (path == '/api/mentor/supervisor/confirm-action') {
            attentionItems.removeWhere((item) => item['id'] == 'pending:act-7');
            return {
              'ok': true,
              'message': 'Пересборка ролика запущена.',
            };
          }
          if (path ==
              '/api/mentor/supervisor/attention/project%3Adept-video%3Aproj-1/dismiss') {
            attentionItems.removeWhere(
              (item) => item['id'] == 'project:dept-video:proj-1',
            );
            return {'ok': true, 'id': 'project:dept-video:proj-1'};
          }
          return const {};
        },
      );
      addTearDown(book.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorPage(store: store, book: book),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('mentor-attention-queue-card')),
        findsOneWidget,
      );
      expect(find.text('Требует внимания'), findsOneWidget);
      expect(find.text('Подтвердить пересборку ролика'), findsOneWidget);
      expect(find.textContaining('Соединить'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('attention-action-pending:act-7')),
      );
      await tester.pumpAndSettle();

      expect(
        recorded.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == '/api/mentor/supervisor/confirm-action' &&
              r.$3?['actionId'] == 'act-7',
        ),
        isTrue,
      );
      expect(find.text('Пересборка ролика запущена.'), findsWidgets);

      await tester.ensureVisible(
        find.byKey(
          const ValueKey('attention-dismiss-project:dept-video:proj-1'),
        ),
      );
      await tester.tap(
        find.byKey(
          const ValueKey('attention-dismiss-project:dept-video:proj-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        recorded.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 ==
                  '/api/mentor/supervisor/attention/project%3Adept-video%3Aproj-1/dismiss',
        ),
        isTrue,
      );
      expect(
        find.byKey(const ValueKey('mentor-attention-queue-card')),
        findsNothing,
      );
      expect(find.text('Система готова'), findsOneWidget);
    },
  );

  testWidgets(
    'Engineering View loads EventBus feed and Skills counter from 7.0 APIs',
    (tester) async {
      final calls = <String>[];
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          calls.add('$method $path');
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/supervisor/attention') {
            return {'items': const <Json>[], 'count': 0};
          }
          if (path == '/api/mentor/skills') return _sampleSkills();
          if (path == '/api/mentor/supervisor/events') return _sampleEvents();
          return const {};
        },
      );
      addTearDown(book.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorPage(store: store, book: book),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('mentor-event-bus-panel')),
        findsNothing,
      );

      await tester.tap(find.text('Показать детали'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('mentor-event-bus-panel')),
        findsOneWidget,
      );
      expect(calls, contains('GET /api/mentor/skills'));
      expect(calls, contains('GET /api/mentor/supervisor/events'));
      expect(find.text('Навыки 7.0'), findsOneWidget);
      expect(find.text('Шина событий (EventBus)'), findsOneWidget);
      expect(
        find.textContaining('Редактор завершил сборку promo.mp4'),
        findsOneWidget,
      );
      expect(find.textContaining('Соединить'), findsNothing);
    },
  );

  testWidgets(
    'Department board shows DAG chain, Skills showcase, Audit Log in Engineering View, and exports .agentpack',
    (tester) async {
      final calls = <String>[];
      String? exportedFileName;
      Json? exportedPack;
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          calls.add('$method $path');
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') return _sampleDepartments();
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/supervisor/attention') {
            return {'items': const <Json>[], 'count': 0};
          }
          if (path == '/api/mentor/skills') return _sampleSkills();
          if (path == '/api/mentor/departments/dept-video/projects') {
            final dept = (_sampleDepartments()['departments'] as List).first;
            return {
              'department': dept,
              'projects': (dept as Json)['latestProjects'],
            };
          }
          if (path == '/api/mentor/departments/dept-video/skills') {
            return {
              'departmentId': 'dept-video',
              'skills': [(_sampleSkills()['skills'] as List).first],
            };
          }
          if (path ==
              '/api/mentor/departments/dept-video/projects/proj-1/audit') {
            return _sampleAudit();
          }
          if (path == '/api/mentor/departments/dept-video/export') {
            return _sampleAgentPack();
          }
          return const {};
        },
      );
      addTearDown(book.dispose);
      await book.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorDepartmentPage(
            book: book,
            departmentId: 'dept-video',
            onExportAgentPack: (fileName, prettyJson, pack) async {
              exportedFileName = fileName;
              exportedPack = pack;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Client Mode: skills showcase + DAG chain visible, audit hidden, no connect buttons.
      expect(
        find.byKey(const ValueKey('department-skills-card')),
        findsOneWidget,
      );
      expect(find.text('Выученные навыки отдела'), findsOneWidget);
      expect(find.text('Чистый экспорт MP4 через FFmpeg'), findsOneWidget);
      expect(find.text('★ 4.8 · ×3'), findsOneWidget);
      expect(find.text('ffmpeg'), findsOneWidget);

      final boardScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('department-dag-chain-proj-1')),
        200,
        scrollable: boardScrollable,
      );
      expect(
        find.byKey(const ValueKey('department-dag-chain-proj-1')),
        findsOneWidget,
      );
      expect(find.text('2/2 готово · передач: 1'), findsOneWidget);
      expect(find.text('→ Монтажёр'), findsOneWidget);
      expect(find.text('После: Сценарист'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('department-audit-log-proj-1')),
        findsNothing,
      );
      expect(find.textContaining('Соединить'), findsNothing);

      // Export .agentpack button.
      await tester.tap(
        find.byKey(const ValueKey('department-export-agentpack-button')),
      );
      await tester.pumpAndSettle();
      expect(calls, contains('GET /api/mentor/departments/dept-video/export'));
      expect(exportedFileName, 'dept-video.agentpack.json');
      expect(exportedPack?['format'], 'openmausbot.agentpack');

      // Switch to Engineering View -> reveals Audit Log and calls audit API.
      await tester.tap(
        find.byKey(const ValueKey('department-details-toggle')),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('department-audit-log-proj-1')),
        250,
        scrollable: boardScrollable,
      );
      expect(
        calls,
        contains(
          'GET /api/mentor/departments/dept-video/projects/proj-1/audit',
        ),
      );
      expect(find.text('Журнал аудита (3)'), findsOneWidget);
      expect(
        find.text('Собран promo.mp4 через Pi Tier 3'),
        findsOneWidget,
      );
      expect(find.textContaining('Соединить'), findsNothing);
    },
  );

  testWidgets(
    'Imports a .agentpack JSON file in 1 click and updates departments list',
    (tester) async {
      final recorded = <(String, String, Json?)>[];
      final departmentsList = List<Json>.from(
        _sampleDepartments()['departments'] as List,
      );
      final store = Workspace();
      addTearDown(store.dispose);

      final book = MentorBook(
        store,
        enablePolling: false,
        call: (method, path, {body, query, timeout = const Duration(seconds: 25)}) async {
          recorded.add((method, path, body));
          if (path == '/api/mentor/supervisor/overview') return _sampleOverview();
          if (path == '/api/mentor/departments') {
            return {'departments': departmentsList};
          }
          if (path == '/api/mentor/supervisor/memory') return _sampleMemory();
          if (path == '/api/mentor/supervisor/attention') {
            return {'items': const <Json>[], 'count': 0};
          }
          if (path == '/api/mentor/skills') return _sampleSkills();
          if (path == '/api/mentor/departments/import') {
            final imported = <String, dynamic>{
              'id': 'dept-design',
              'name': 'Дизайн-студия',
              'description': 'Баннеры и визуал',
              'icon': '🎨',
              'orchestratorBotId': 'bot-design-lead',
              'memberBotIds': ['bot-design-lead', 'bot-artist'],
              'roles': [
                {
                  'botId': 'bot-artist',
                  'roleTitle': 'Дизайнер',
                  'responsibility': 'Готовит обложки',
                  'botName': 'Художник',
                },
              ],
              'maxRounds': 2,
              'createdAt': '2026-12-25T00:11:00Z',
              'updatedAt': '2026-12-25T00:11:00Z',
              'latestProjects': const <Json>[],
            };
            departmentsList.insert(0, imported);
            return {
              'ok': true,
              'department': imported,
              'importedBotsCount': 2,
              'importedSkillsCount': 1,
            };
          }
          return const {};
        },
      );
      addTearDown(book.dispose);

      final packBytes = utf8.encode(jsonEncode(_sampleAgentPack()));

      await tester.pumpWidget(
        MaterialApp(
          theme: mausTheme(Brightness.dark, AppSkin.obsidian),
          home: MentorPage(
            store: store,
            book: book,
            pickAgentPack: () async => (
              name: 'design-studio.agentpack.json',
              bytes: packBytes,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('mentor-import-agentpack-button')),
      );
      await tester.tap(
        find.byKey(const ValueKey('mentor-import-agentpack-button')),
      );
      await tester.pumpAndSettle();

      expect(
        recorded.any(
          (r) =>
              r.$1 == 'POST' &&
              r.$2 == '/api/mentor/departments/import' &&
              (r.$3?['pack'] as Json?)?['format'] == 'openmausbot.agentpack',
        ),
        isTrue,
      );
      expect(find.text('Дизайн-студия'), findsOneWidget);
      expect(find.textContaining('Соединить'), findsNothing);
    },
  );
}
