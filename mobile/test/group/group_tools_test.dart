import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/settings/app_settings.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/features/group/presentation/screens/free_time_screen.dart';
import 'package:studyplan/features/group/presentation/screens/group_screen.dart';
import 'package:studyplan/features/group/presentation/screens/teams_screen.dart';
import 'package:studyplan/features/polls/presentation/screens/polls_screen.dart';
import 'package:studyplan/features/profile/presentation/screens/profile_screen.dart';
import 'package:studyplan/features/projects/presentation/screens/projects_screen.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

import 'group_test_utils.dart';

const _group = {
  'id': 'g1',
  'title': 'BDA-2601',
  'invite_code': 'ABC123',
  'semester': 1,
  'semester_start': null,
};

const _members = [
  {'id': 'u1', 'name': 'Айгерим', 'skills': ['Flutter']},
  {'id': 'u2', 'name': 'Данияр', 'skills': <String>[]},
  {'id': 'u3', 'name': 'Тимур', 'skills': <String>[]},
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the group screen opens polls, projects, free time and teams', (
    tester,
  ) async {
    usePhoneSize(tester, const Size(360, 1400));
    final db = AppDatabase(NativeDatabase.memory());
    final api = fakeApi({
      'GET /groups/me': (_) => {'group': _group, 'members': _members},
      'GET /polls': (_) => {'polls': <Object>[]},
    });

    await tester.pumpWidget(
      wrapApp(GroupScreen(db: db, apiClient: api, userId: 'u1', group: _group)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Совместная работа'), findsOneWidget);
    final targets = <String, Type>{
      'group_polls': PollsScreen,
      'group_projects': ProjectsScreen,
      'group_free_time': FreeTimeScreen,
      'group_teams': TeamsScreen,
    };
    for (final entry in targets.entries) {
      await tester.tap(find.byKey(ValueKey(entry.key)));
      await tester.pumpAndSettle();
      expect(find.byType(entry.value), findsOneWidget, reason: entry.key);
      expect(tester.takeException(), isNull, reason: entry.key);
      Navigator.of(tester.element(find.byType(entry.value))).pop();
      await tester.pumpAndSettle();
    }

    await disposeWithDb(tester, db);
  });

  testWidgets('members with skills from the server reach the team screen', (
    tester,
  ) async {
    usePhoneSize(tester, const Size(360, 1400));
    final db = AppDatabase(NativeDatabase.memory());
    final api = fakeApi({
      'GET /groups/me': (_) => {'group': _group, 'members': _members},
    });

    await tester.pumpWidget(
      wrapApp(GroupScreen(db: db, apiClient: api, userId: 'u1', group: _group)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group_teams')));
    await tester.pumpAndSettle();

    final screen = tester.widget<TeamsScreen>(find.byType(TeamsScreen));
    expect(screen.members.first.skills, ['Flutter']);
    expect(screen.groupId, 'g1');

    await disposeWithDb(tester, db);
  });

  group('profile skills', () {
    Future<AppDatabase> pump(WidgetTester tester, api, Map<String, dynamic> user) async {
      usePhoneSize(tester, const Size(390, 1400));
      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ru'),
        supportedLocales: kSupportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: ProfileScreen(
          db: db,
          apiClient: api,
          settings: AppSettings(),
          user: user,
          onLogout: () {},
        ),
      ));
      await tester.pumpAndSettle();
      return db;
    }

    testWidgets('are shown and saved through PATCH /auth/me', (tester) async {
      Object? sent;
      final api = fakeApi({
        'PATCH /auth/me': (options) {
          sent = options.data;
          return {
            'user': {'id': 'u1', 'name': 'Test User', 'skills': ['Flutter', 'SQL']},
          };
        },
      });
      final db = await pump(tester, api, {'id': 'u1', 'name': 'Test User', 'skills': ['Flutter']});

      expect(find.text('Навыки'), findsOneWidget);
      expect(find.text('Flutter'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('profile_skills')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('skill_input')), 'SQL');
      await tester.tap(find.byKey(const ValueKey('skill_add')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      expect(sent, {
        'skills': ['Flutter', 'SQL'],
      });
      expect(find.text('Flutter, SQL'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('a failed save keeps the old skills and says so', (tester) async {
      final api = fakeApi({
        'PATCH /auth/me': (options) => throw offline(options),
      });
      final db = await pump(tester, api, {'id': 'u1', 'name': 'Test User'});

      expect(find.text('Не указаны'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile_skills')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('skill_input')), 'SQL');
      await tester.tap(find.byKey(const ValueKey('skill_add')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      expect(find.text('Не удалось сохранить навыки'), findsOneWidget);
      expect(find.text('Не указаны'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('are not offered to a guest', (tester) async {
      final db = await pump(tester, fakeApi({}), {'id': 'guest', 'name': 'Гость'});

      expect(find.byKey(const ValueKey('profile_skills')), findsNothing);

      await disposeWithDb(tester, db);
    });
  });
}
