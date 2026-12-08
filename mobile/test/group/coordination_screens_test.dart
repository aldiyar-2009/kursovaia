import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/group/presentation/screens/free_time_screen.dart';
import 'package:studyplan/features/group/presentation/screens/teams_screen.dart';
import 'package:studyplan/features/profile/presentation/widgets/skills_sheet.dart';

import 'group_test_utils.dart';

const _members = [
  GroupMember(id: 'u1', name: 'Айгерим', skills: ['Flutter']),
  GroupMember(id: 'u2', name: 'Данияр', skills: ['SQL']),
  GroupMember(id: 'u3', name: 'Тимур'),
  GroupMember(id: 'u4', name: 'Дана'),
];

Map<String, dynamic> _slot(String date, String start, String end, {int free = 4}) => {
  'date': date,
  'start': start,
  'end': end,
  'free_count': free,
  'total': 4,
};

Map<String, dynamic> _member(String id, String name, [List<String> skills = const []]) => {
  'id': id,
  'name': name,
  'skills': skills,
};

/// Lets drift answer (real async) between frames.
Future<void> _settleDb(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('FreeTimeScreen', () {
    Widget screen(AppDatabase db, ApiClient api, {List<GroupMember> members = _members}) => wrapApp(
      FreeTimeScreen(
        db: db,
        apiClient: api,
        userId: 'u1',
        groupId: 'g1',
        members: members,
        now: () => DateTime(2026, 11, 26, 10),
      ),
    );

    testWidgets('a group of two gets an explanation instead of the form', (tester) async {
      usePhoneSize(tester);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(screen(db, fakeApi({}), members: _members.take(2).toList()));
      await tester.pumpAndSettle();

      expect(find.textContaining('от трёх человек'), findsOneWidget);
      expect(find.byKey(const ValueKey('free_time_find')), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('sends the chosen people and week, lists windows and warnings', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      Object? sent;
      final api = fakeApi({
        'POST /groups/free-time': (options) {
          sent = options.data;
          return {
            'slots': [
              _slot('2026-11-30', '10:30', '12:00'),
              _slot('2026-12-01', '14:00', '16:00'),
            ],
            'without_schedule': [_member('u4', 'Дана')],
          };
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      // The caller cannot be removed; a classmate can.
      await tester.tap(find.byKey(const ValueKey('free_member_u1')));
      await tester.tap(find.byKey(const ValueKey('free_member_u3')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();

      expect(sent, {
        'member_ids': ['u1', 'u2', 'u4'],
        'from': '2026-11-26',
        'to': '2026-12-02',
        'duration_min': 90,
      });
      expect(find.textContaining('10:30–12:00'), findsOneWidget);
      expect(find.text('Свободны все 4'), findsNWidgets(2));
      expect(find.textContaining('Нет расписания в приложении: Дана'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('fewer than three selected people blocks the search', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(screen(db, fakeApi({})));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_member_u3')));
      await tester.tap(find.byKey(const ValueKey('free_member_u4')));
      await tester.pump();

      expect(find.text('Выберите хотя бы двух одногруппников'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byKey(const ValueKey('free_time_find')));
      expect(button.onPressed, isNull);

      await disposeWithDb(tester, db);
    });

    testWidgets('a window becomes a group task due at its start', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/free-time': (_) => {
          'slots': [_slot('2026-11-30', '10:30', '12:00')],
          'without_schedule': <Object>[],
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();
      // Nothing is published by a tap on the window: it opens a sheet with
      // a labelled action, a title field and an explicit «publish» step.
      await tester.tap(find.byKey(const ValueKey('free_slot_0')));
      await tester.pumpAndSettle();
      expect((await tester.runAsync(() => db.select(db.tasks).get()))!, isEmpty);
      await tester.tap(find.byKey(const ValueKey('free_slot_task')));
      await tester.pumpAndSettle();
      expect(find.textContaining('появится у всех участников группы'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('free_task_title')), 'Обсуждаем курсовую');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Опубликовать задачу группе'));
      await _settleDb(tester);

      final task = (await tester.runAsync(() => db.select(db.tasks).getSingle()))!;
      expect(task.isGroup, isTrue);
      expect(task.groupId, 'g1');
      expect(task.title, 'Обсуждаем курсовую');
      expect(task.dueDate!.toInt(), DateTime(2026, 11, 30, 10, 30).millisecondsSinceEpoch);
      expect(task.syncStatus, 'pending_create');
      expect(find.text('Групповая задача создана'), findsOneWidget);
      // The row says so, and the same time cannot be published twice.
      expect(find.textContaining('Задача создана: 10:30'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('free_slot_0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('free_slot_task')), findsNothing);
      expect(find.text('Групповая задача на это время уже создана.'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('windows that are over are not offered; today starts from now', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      // «Now» is 26 November, 10:00.
      final api = fakeApi({
        'POST /groups/free-time': (_) => {
          'slots': [
            _slot('2026-11-26', '09:00', '11:00'), // 60 minutes left: too short for 90
            _slot('2026-11-26', '09:00', '14:00'), // usable from 10:00
            _slot('2026-11-27', '09:00', '10:30'),
          ],
          'without_schedule': <Object>[],
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();

      expect(find.textContaining('09:00–11:00'), findsNothing);
      expect(find.textContaining('09:00–14:00'), findsNothing);
      expect(find.textContaining('10:00–14:00'), findsOneWidget);
      expect(find.textContaining('09:00–10:30'), findsOneWidget);
      expect(find.byKey(const ValueKey('free_slot_2')), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('picked windows are offered as poll options', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      Object? poll;
      final api = fakeApi({
        'POST /groups/free-time': (_) => {
          'slots': [
            _slot('2026-11-30', '10:30', '12:00', free: 3),
            _slot('2026-12-01', '14:00', '16:00', free: 3),
          ],
          'without_schedule': <Object>[],
        },
        'POST /polls': (options) {
          poll = options.data;
          return {
            'poll': {'id': 'p1', 'question': 'Когда встречаемся?', 'options': <Object>[]},
          };
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Показаны лучшие варианты'), findsOneWidget);
      expect(find.text('Свободны 3 из 4'), findsNWidgets(2));

      // A window gives a concrete 90-minute meeting, not «14:00–16:00».
      await tester.tap(find.byKey(const ValueKey('free_slot_1')));
      await tester.pumpAndSettle();
      expect(find.text('Встреча: 14:00–15:30'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('free_start_870')));
      await tester.pump();
      expect(find.text('Встреча: 14:30–16:00'), findsOneWidget);
      // 15:00 would end after the window.
      expect(find.byKey(const ValueKey('free_start_900')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('free_slot_to_poll')));
      await tester.pumpAndSettle();
      // One time is not a poll yet.
      expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Вынести на голосование (1)')).onPressed,
        isNull,
      );
      expect(find.textContaining('В опрос: 14:30'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('free_slot_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_slot_to_poll')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Вынести на голосование (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Создать'));
      await tester.pumpAndSettle();

      final sent = poll as Map;
      expect(sent['question'], 'Когда встречаемся?');
      final options = (sent['options'] as List).cast<String>();
      expect(options.length, 2);
      // In date order, each exactly as long as the meeting.
      expect(options[0], contains('10:30–12:00'));
      expect(options[1], contains('14:30–16:00'));
      expect(find.text('Опрос создан'), findsOneWidget);
      expect(find.text('Открыть опросы'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('too few timetables in the group is explained, not shown as "no windows"', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/free-time': (_) => {
          'slots': <Object>[],
          'too_few_schedules': true,
          'without_schedule': [_member('u3', 'Тимур'), _member('u4', 'Дана')],
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();

      expect(find.textContaining('хотя бы у двух одногруппников'), findsOneWidget);
      expect(find.textContaining('Общих окон не нашлось'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('offline search explains that it needs a connection', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/free-time': (options) => throw offline(options),
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free_time_find')));
      await tester.pumpAndSettle();

      expect(find.textContaining('только онлайн'), findsOneWidget);

      await disposeWithDb(tester, db);
    });
  });

  group('TeamsScreen', () {
    Map<String, dynamic> suggestion(int seed, {bool swapped = false}) => {
      'seed': seed,
      'teams': [
        {
          'members': [
            _member('u1', 'Айгерим', ['Flutter']),
            swapped ? _member('u4', 'Дана') : _member('u2', 'Данияр', ['SQL']),
          ],
          'skills': ['Flutter', 'SQL'],
          'shared_free_hours': 6,
        },
        {
          'members': [
            _member('u3', 'Тимур'),
            swapped ? _member('u2', 'Данияр', ['SQL']) : _member('u4', 'Дана'),
          ],
          'skills': <String>[],
          'shared_free_hours': 12,
        },
      ],
    };

    Widget screen(AppDatabase db, ApiClient api, {List<GroupMember> members = _members}) => wrapApp(
      Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => TeamsScreen(db: db, apiClient: api, userId: 'u1', groupId: 'g1', members: members),
        ),
      ),
    );

    testWidgets('a group of two cannot be split', (tester) async {
      usePhoneSize(tester);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(screen(db, fakeApi({}), members: _members.take(2).toList()));
      await tester.pumpAndSettle();

      expect(find.textContaining('хотя бы три человека'), findsOneWidget);
      expect(find.byKey(const ValueKey('teams_suggest')), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('shows teams with skills and hours; shuffle asks for another seed', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final requests = <Object?>[];
      final api = fakeApi({
        'POST /groups/teams/suggest': (options) {
          requests.add(options.data);
          return requests.length == 1 ? suggestion(41) : suggestion(42, swapped: true);
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('team_size_minus')));
      await tester.pump();
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();

      expect(requests.single, {'team_size': 2});
      expect(find.text('Команда 1'), findsOneWidget);
      expect(find.text('Команда 2'), findsOneWidget);
      expect(find.text('Общее свободное время: 6 ч в неделю'), findsOneWidget);
      expect(find.byKey(const ValueKey('team_0_u2')), findsOneWidget);
      expect(find.text('SQL'), findsOneWidget);
      expect(find.text('Навыки не указаны'), findsNWidgets(2));
      // Teams of two were asked for and made: nothing to explain.
      expect(find.byKey(const ValueKey('teams_uneven_note')), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Перемешать'));
      await tester.pumpAndSettle();

      expect(requests.last, {'team_size': 2, 'seed': 42});
      expect(find.byKey(const ValueKey('team_0_u4')), findsOneWidget);

      // Another size makes the line-up on screen stale: it is removed.
      await tester.tap(find.byKey(const ValueKey('team_size_plus')));
      await tester.pump();
      expect(find.text('Команда 1'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('shuffle tries other seeds and says so when the line-up stays the same', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final seeds = <Object?>[];
      final api = fakeApi({
        'POST /groups/teams/suggest': (options) {
          final seed = (options.data as Map)['seed'] as int?;
          seeds.add(seed);
          // The same people whatever the seed, only the team order differs.
          final teams = (suggestion(seed ?? 41)['teams'] as List).toList();
          return {'seed': seed ?? 41, 'teams': seed == null ? teams : teams.reversed.toList()};
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();
      // Size 3 in a group of four gives 2 + 2: explained.
      expect(find.byKey(const ValueKey('teams_uneven_note')), findsOneWidget);
      expect(find.textContaining('2 + 2'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Перемешать'));
      await tester.pumpAndSettle();

      expect(seeds, [null, 42, 43, 44, 45]);
      expect(find.textContaining('Перемешивание дало тот же состав'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('teams become projects with their members', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/teams/suggest': (_) => suggestion(41),
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Создать проекты'));
      await _settleDb(tester);

      // Nothing is created before the user has seen and confirmed the list.
      expect((await tester.runAsync(() => db.select(db.projects).get()))!, isEmpty);
      expect(find.text('Создать проекты для команд?'), findsOneWidget);
      expect(find.textContaining('Проекты сразу увидит вся группа'), findsOneWidget);
      expect(find.text('Айгерим, Данияр'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('team_project_title_0')), 'Курсовая: бэкенд');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('teams_confirm_create')));
      await _settleDb(tester);

      final projects = (await tester.runAsync(
        () => (db.select(db.projects)).get(),
      ))!..sort((a, b) => a.title.compareTo(b.title));
      expect(projects.map((p) => p.title), ['Команда 2', 'Курсовая: бэкенд']);
      expect(ProjectDao.memberIdsOf(projects[0]), ['u3', 'u4']);
      expect(ProjectDao.memberIdsOf(projects[1]), ['u1', 'u2']);
      // The creator is remembered: they may delete a project nobody uses.
      expect(projects.every((p) => p.creatorId == 'u1'), isTrue);
      expect(projects.every((p) => p.groupId == 'g1' && p.syncStatus == 'pending_create'), isTrue);

      await disposeWithDb(tester, db);
    });

    testWidgets('cancelling the confirmation creates nothing', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/teams/suggest': (_) => suggestion(41),
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Создать проекты'));
      await _settleDb(tester);
      await tester.tap(find.byIcon(Icons.close));
      await _settleDb(tester);

      expect((await tester.runAsync(() => db.select(db.projects).get()))!, isEmpty);
      expect(find.text('Команда 1'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('a team of one has no shared time line; a double tap creates projects once', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/teams/suggest': (_) => {
          'seed': 1,
          'teams': [
            {
              'members': [_member('u1', 'Айгерим'), _member('u2', 'Данияр')],
              'skills': <String>[],
              'shared_free_hours': 6,
            },
            {
              'members': [_member('u3', 'Тимур')],
              'skills': <String>[],
              'shared_free_hours': null,
            },
          ],
        },
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Общее свободное время'), findsOneWidget);

      final create = find.widgetWithText(FilledButton, 'Создать проекты');
      await tester.tap(create);
      await tester.tap(create, warnIfMissed: false);
      await _settleDb(tester);
      final confirm = find.byKey(const ValueKey('teams_confirm_create'));
      expect(confirm, findsOneWidget);
      await tester.tap(confirm);
      await tester.tap(confirm, warnIfMissed: false);
      await _settleDb(tester);

      final projects = (await tester.runAsync(() => db.select(db.projects).get()))!;
      expect(projects.length, 2);

      await disposeWithDb(tester, db);
    });

    testWidgets('too small a group for the size is explained', (tester) async {
      usePhoneSize(tester, const Size(360, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'POST /groups/teams/suggest': (options) => throw DioBadRequest.of(options),
      });

      await tester.pumpWidget(screen(db, api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teams_suggest')));
      await tester.pumpAndSettle();

      expect(find.text('Для такого размера команд в группе слишком мало людей.'), findsOneWidget);

      await disposeWithDb(tester, db);
    });
  });

  group('skills sheet', () {
    Future<List<String>?> open(WidgetTester tester, List<String> initial) async {
      List<String>? result;
      await tester.pumpWidget(wrapApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showSkillsSheet(context, initial),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('adds trimmed skills without repeats and removes them', (tester) async {
      usePhoneSize(tester);
      await open(tester, ['Flutter']);

      await tester.enterText(find.byKey(const ValueKey('skill_input')), ' SQL ');
      await tester.tap(find.byKey(const ValueKey('skill_add')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('skill_input')), 'flutter');
      await tester.tap(find.byKey(const ValueKey('skill_add')));
      await tester.pump();

      expect(find.byKey(const ValueKey('skill_SQL')), findsOneWidget);
      expect(find.byKey(const ValueKey('skill_flutter')), findsNothing);

      await tester.tap(find.byTooltip('Убрать «Flutter»'));
      await tester.pump();
      expect(find.byKey(const ValueKey('skill_Flutter')), findsNothing);
    });

    testWidgets('the eleventh skill cannot be added', (tester) async {
      usePhoneSize(tester, const Size(360, 1200));
      await open(tester, [for (var i = 1; i <= 10; i++) 'Навык $i']);

      expect(find.text('Не больше 10 навыков'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('skill_add'))).onPressed, isNull);
    });

    test('skillsOf reads the tags of a stored user', () {
      expect(skillsOf({'skills': ['a', 1, 'b']}), ['a', 'b']);
      expect(skillsOf({}), isEmpty);
    });
  });
}
