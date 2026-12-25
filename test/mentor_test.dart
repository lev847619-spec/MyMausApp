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

Json _sampleOverview() => {
  'threads': [
    {
      'id': 'factory',
      'kind': 'factory',
      'title': 'Фабрика 6.5',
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
          'title': 'Промо-ролик Няньки 6.5',
          'goal': 'Собрать промо-ролик и обложку',
          'complexity': 'medium',
          'estimatedTime': '3 мин',
          'confidence': 0.92,
          'status': 'completed',
          'roundsExecuted': 2,
          'maxRounds': 3,
          'finalSummary': 'Ролик и обложка готовы и проверены ОТК.',
          'bossCallsCount': 0,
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('parses Mentor 6.5 models and excludes protected homework bot', () {
    final overview = MentorOverview.fromJson(_sampleOverview());
    expect(overview.tierStatus.goModelOnline, isTrue);
    expect(overview.memorySummary?.learningsCount, 12);
    expect(overview.memorySummary?.mistakesCount, 4);
    expect(overview.botThreads.map((t) => t.targetId), ['bot-editor']);
    expect(
      isProtectedStudyBot(id: 'study_telegram_agent', name: 'Мой бот'),
      isTrue,
    );

    final depts = [
      for (final item in objects(_sampleDepartments()['departments']))
        MentorDepartmentSummary.fromJson(item),
    ];
    expect(depts.single.latestProject?.qualityGate?.passed, isTrue);
    expect(depts.single.latestProject?.qualityGate?.hadAutoReturn, isTrue);
    expect(depts.single.latestProject?.outputFiles.length, 2);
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

      expect(find.text('Система готова'), findsOneWidget);
      expect(find.text('Что-то не так'), findsOneWidget);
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
      expect(find.text('Промо-ролик Няньки 6.5'), findsOneWidget);
      expect(find.textContaining('ОТК пройден'), findsOneWidget);
      expect(find.text('Монтаж видео'), findsOneWidget);
      expect(find.text('promo.mp4'), findsOneWidget);
      expect(find.text('cover.png'), findsOneWidget);
      expect(find.textContaining('Соединить'), findsNothing);
    },
  );
}
