// UX round 2 (N1–N10, U7, U24): rules and widgets changed after the second
// tester pass.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/settings/app_settings.dart'
    show kSupportedLocales;
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/features/college/data/college_models.dart';
import 'package:studyplan/features/college/data/college_repository.dart';
import 'package:studyplan/features/college/domain/college_analytics.dart';
import 'package:studyplan/features/college/presentation/college_assignments_view.dart';
import 'package:studyplan/features/college/presentation/college_grades_screen.dart';
import 'package:studyplan/features/events/presentation/events_screen.dart';
import 'package:studyplan/features/events/data/events_repository.dart';
import 'package:studyplan/features/home/presentation/screens/home_screen.dart';
import 'package:studyplan/features/main_shell/presentation/screens/main_shell_screen.dart';
import 'package:studyplan/features/schedule/domain/schedule_rules.dart';
import 'package:studyplan/features/schedule/presentation/screens/schedule_screen.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

import '../group/group_test_utils.dart' show fakeApi, offline, disposeWithDb;

final _ru = lookupAppLocalizations(const Locale('ru'));

Lesson _lesson(
  String id, {
  required int day,
  String? from,
  String? to,
  String? specific,
  bool? even,
  bool deleted = false,
}) => Lesson(
  id: id,
  subjectId: 's1',
  userId: 'u1',
  dayOfWeek: day,
  startTime: '08:00',
  endTime: '09:35',
  lessonType: 'practice',
  isEvenWeek: even,
  specificDate: specific,
  validFrom: from,
  validTo: to,
  isCancelled: false,
  isDeleted: deleted,
  updatedAt: BigInt.one,
  syncStatus: 'synced',
);

/// The third-year timetable as the server has it: theory until 12 October,
/// production training from 13 October to 9 November, nothing later.
List<CollegeLesson> _thirdYear() => [
  for (final (from, to, subject) in [
    ('2026-09-01', '2026-10-12', 'Теория'),
    ('2026-10-13', '2026-11-09', 'Производственное обучение'),
  ])
    for (var day = 1; day <= 5; day++)
      CollegeLesson(
        dayOfWeek: day,
        pairNo: 1,
        startTime: '08:00',
        endTime: '09:35',
        subject: subject,
        validFrom: from,
        validTo: to,
      ),
];

Widget _app(Widget home, {Locale locale = const Locale('ru')}) => MaterialApp(
  theme: AppTheme.light(),
  locale: locale,
  supportedLocales: kSupportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _settleDb(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

Map<String, dynamic> _snapshot({String syncedAt = '2026-11-28T08:00:00Z'}) => {
  'profile': {'group': 'ПО2501', 'course': 2},
  'synced_at': syncedAt,
  'subjects': [
    {
      'id': 1,
      'name': 'Разработка игр',
      'kind': 'Теоретическое обучение',
      'teacher': 'Иванова А.',
      'average': 91.0,
      'grades': [
        {'date': '2026-09-10', 'value': 90, 'label': '90', 'theme': 'Unity'},
        {'date': '2026-11-20', 'value': 92, 'label': '92', 'theme': 'Сцены'},
      ],
    },
    {
      'id': 2,
      'name': 'Разработка игр',
      'kind': 'Производственное обучение',
      'teacher': 'Иванова А.',
      'average': 70.0,
      'grades': [
        {'date': '2026-11-25', 'value': 70, 'label': '70'},
      ],
    },
    {'id': 3, 'name': 'Практика', 'grades': <Object>[]},
  ],
  'stats': {'gpa': 84.0, 'grades_count': 3, 'absences': 1},
  'assignments': [
    {
      'id': 7,
      'title': 'Лабораторная 3',
      'subject': 'ПМ05-Проектирование программного обеспечения',
      'expires_at': '2030-01-10T10:00:00Z',
      'status': 'В ожидании',
      'is_current': true,
    },
  ],
};

void main() {
  group('N1: timetable that is over or has not begun', () {
    test('span of a bounded timetable is its first and last class day', () {
      final span = scheduleSpan(
        lessons: [
          _lesson('a', day: 3, from: '2026-09-01', to: '2026-10-12'),
          _lesson('b', day: 5, from: '2026-10-13', to: '2026-11-09'),
        ],
        lmsClasses: const [],
      );
      // 1 Sep 2026 is a Tuesday: the first Wednesday is 2 Sep.
      expect(span.first, DateTime(2026, 9, 2));
      // 9 Nov 2026 is a Monday: the last Friday in range is 6 Nov.
      expect(span.last, DateTime(2026, 11, 6));
      expect(span.endedBefore(DateTime(2026, 11, 28)), isTrue);
      expect(span.endedBefore(DateTime(2026, 11, 6)), isFalse);
      expect(span.startsAfter(DateTime(2026, 8, 20)), isTrue);
      expect(span.startsAfter(DateTime(2026, 9, 2)), isFalse);
    });

    test('a lesson without an end date keeps the timetable open-ended', () {
      final span = scheduleSpan(
        lessons: [
          _lesson('a', day: 1, from: '2026-09-01', to: '2026-10-12'),
          _lesson('b', day: 2),
        ],
        lmsClasses: const [],
      );
      expect(span.last, isNull);
      expect(span.first, isNull);
      expect(span.endedBefore(DateTime(2027, 1, 1)), isFalse);
    });

    test('deleted lessons and an empty timetable have no span', () {
      final span = scheduleSpan(
        lessons: [_lesson('a', day: 1, to: '2026-10-12', deleted: true)],
        lmsClasses: const [],
      );
      expect(span.first, isNull);
      expect(span.last, isNull);
    });

    test('week parity is respected when looking for the last class', () {
      // Monday 9 Nov 2026 is week 11 (odd) from 1 September.
      final span = scheduleSpan(
        lessons: [
          _lesson('a', day: 1, from: '2026-09-01', to: '2026-11-09', even: true),
        ],
        lmsClasses: const [],
      );
      expect(span.last, DateTime(2026, 11, 2));
    });

    test('one-off lessons extend the span', () {
      final span = scheduleSpan(
        lessons: [
          _lesson('a', day: 1, from: '2026-09-01', to: '2026-10-12'),
          _lesson('b', day: 4, specific: '2026-12-03'),
        ],
        lmsClasses: const [],
      );
      expect(span.last, DateTime(2026, 12, 3));
    });

    test('import result knows whether the timetable is still in force', () {
      final result = TimetableImport.of(_thirdYear());
      expect(result.count, 10);
      expect(result.validFrom, '2026-09-01');
      expect(result.validTo, '2026-11-09');
      expect(result.periodOn(DateTime(2026, 11, 28)), TimetablePeriod.expired);
      expect(result.periodOn(DateTime(2026, 11, 9)), TimetablePeriod.current);
      expect(result.periodOn(DateTime(2026, 8, 31)), TimetablePeriod.upcoming);
      expect(
        TimetableImport.of(const []).periodOn(DateTime(2026, 11, 28)),
        TimetablePeriod.current,
      );
    });

    test('message after loading says until when an old timetable was valid', () async {
      await initializeDateFormatting('ru');
      final result = TimetableImport.of(_thirdYear());
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', result, DateTime(2026, 11, 28)),
        'Расписание группы ПО2406 действовало до 9 ноября. '
        'Новое ещё не загружено на сервер',
      );
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', result, DateTime(2026, 10, 20)),
        'Расписание группы ПО2406 загружено: 10 пар',
      );
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', result, DateTime(2026, 8, 20)),
        'Расписание группы ПО2406 загружено: 10 пар. Начнёт действовать 1 сентября',
      );
      expect(
        timetableImportMessage(
          _ru,
          'ru',
          'ПО2406',
          TimetableImport.of(const []),
          DateTime(2026, 11, 28),
        ),
        'Для группы ПО2406 расписания нет',
      );
    });

    testWidgets('imported periods are both shown; after the last one the '
        'screen explains and leads to the last week', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(
        () => applyTimetable(db, 'u1', 'ПО2406', _thirdYear()),
      );
      // Both periods are in drift: a day of the second one has its class.
      final lessons = await tester.runAsync(() => db.select(db.lessons).get());
      expect(
        entriesForDay(
          DateTime(2026, 11, 4),
          lessons: lessons!,
          lmsClasses: const [],
        ),
        hasLength(1),
      );

      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            today: DateTime(2026, 11, 28),
            onImportTimetable: () {},
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.text('В этот день пар нет'), findsNothing);
      expect(find.byKey(const ValueKey('schedule-ended')), findsOneWidget);
      expect(find.text('Расписание закончилось 9 ноября'), findsOneWidget);
      expect(find.textContaining('ещё не загружено на сервер'), findsOneWidget);

      await tester.tap(find.text('Показать последнюю неделю с парами'));
      await tester.pump();
      expect(find.text('9 ноября – 15 ноября'), findsOneWidget);
      expect(find.text('Производственное обучение'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-ended')), findsNothing);

      // A free day inside the timetable is still just a free day.
      await tester.tap(find.byTooltip('Предыдущая неделя'));
      await tester.pump();
      await tester.tap(find.text('8'));
      await tester.pump();
      expect(find.text('В этот день пар нет'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-ended')), findsNothing);

      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('a timetable that has not begun says when it starts', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(
        () => applyTimetable(db, 'u1', 'ПО2406', _thirdYear()),
      );
      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            today: DateTime(2026, 8, 20),
            onImportTimetable: () {},
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.byKey(const ValueKey('schedule-not-started')), findsOneWidget);
      expect(find.text('Расписание начнётся 1 сентября'), findsOneWidget);
      await tester.tap(find.text('Показать первую неделю с парами'));
      await tester.pump();
      expect(find.text('Теория'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('an ordinary free day keeps the short text', (tester) async {
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db
            .into(db.subjects)
            .insert(
              SubjectsCompanion.insert(
                id: 's1',
                userId: 'u1',
                title: 'Алгебра',
                updatedAt: BigInt.one,
              ),
            );
        await db
            .into(db.lessons)
            .insert(
              LessonsCompanion.insert(
                id: 'l1',
                subjectId: 's1',
                userId: 'u1',
                dayOfWeek: 2,
                startTime: '10:00',
                endTime: '11:00',
                updatedAt: BigInt.one,
              ),
            );
      });
      await tester.pumpWidget(
        _app(
          ScheduleScreen(db: db, userId: 'u1', today: DateTime(2026, 11, 28)),
        ),
      );
      await _settleDb(tester);
      expect(find.text('В этот день пар нет'), findsOneWidget);
      await disposeWithDb(tester, db);
    });
  });

  group('N2–N6: college', () {
    test('subject rows: kind for namesakes, no «0 оценок»', () {
      final snap = SnSnapshot.fromJson(_snapshot());
      final [theory, production, practice] = snap.subjects;
      expect(hasNamesake(theory, snap.subjects), isTrue);
      expect(hasNamesake(practice, snap.subjects), isFalse);
      expect(
        subjectRowSubtitle(_ru, theory, snap.subjects),
        'Теоретическое обучение · Иванова А. · 2 оценки',
      );
      expect(
        subjectRowSubtitle(_ru, production, snap.subjects),
        'Производственное обучение · Иванова А. · 1 оценка',
      );
      expect(subjectRowSubtitle(_ru, practice, snap.subjects), 'оценок пока нет');
    });

    test('latest marks are taken across subjects, newest first', () {
      final snap = SnSnapshot.fromJson(_snapshot());
      final latest = latestGrades(snap.subjects, limit: 2);
      expect(latest.map((e) => e.$2.date), ['2026-11-25', '2026-11-20']);
      expect(latest.first.$1.id, '2');
    });

    test('assignment deadline is on its own line before the subject', () {
      expect(
        assignmentSubtitle(
          subject: 'ПМ05-Проектирование программного обеспечения',
          due: '5 нояб.',
          inTasks: 'в задачах',
        ),
        '5 нояб. · в задачах\nПМ05-Проектирование программного обеспечения',
      );
      expect(assignmentSubtitle(subject: 'Физика'), 'Физика');
      expect(assignmentSubtitle(subject: '', due: 'завтра'), 'завтра');
    });

    testWidgets('refresh shows progress for the whole request and reports '
        'the outcome', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      const refreshed = '2026-11-28T08:05:00Z';
      var fail = false;
      final repo = CollegeRepository(
        apiClient: fakeApi({
          'GET /college/snapshot': (_) => {'snapshot': _snapshot()},
          'POST /college/refresh': (o) {
            if (fail) throw offline(o);
            return {'snapshot': _snapshot(syncedAt: refreshed)};
          },
        }),
        db: db,
      );

      await tester.pumpWidget(_app(CollegeGradesScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('college_refreshing')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('college_refresh')));
      await tester.pump();
      expect(find.byKey(const ValueKey('college_refreshing')), findsOneWidget);
      expect(find.text('Обновляем данные из SmartNation…'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('college_refreshing')), findsNothing);
      expect(find.text('Данные из SmartNation обновлены'), findsOneWidget);

      // Same time from the server: it did not re-read SmartNation.
      await tester.tap(find.byKey(const ValueKey('college_refresh')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные уже свежие'), findsOneWidget);

      fail = true;
      await tester.tap(find.byKey(const ValueKey('college_refresh')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Не удалось обновить'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('a cleared demo does not promise a SmartNation download', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CollegeRepository(
        apiClient: fakeApi({
          'GET /college/snapshot': (_) => {'snapshot': null},
        }),
        db: db,
      );
      await tester.pumpWidget(
        _app(CollegeGradesScreen(repository: repo, isDemo: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Демо-данные удалены'), findsOneWidget);
      expect(find.textContaining('Сервер ещё загружает'), findsNothing);
      expect(find.text('Обновить из SmartNation'), findsNothing);
      // Nor the app bar button: a cleared demo has nothing to refresh.
      expect(find.byKey(const ValueKey('college_refresh')), findsNothing);
      expect(find.byTooltip('Обновить из SmartNation'), findsNothing);

      await tester.pumpWidget(
        _app(
          Scaffold(
            body: CollegeAssignmentsView(
              db: db,
              userId: 'u1',
              repository: repo,
              isDemo: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Демо-данные удалены'), findsOneWidget);
      expect(find.textContaining('Сервер ещё загружает'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('Home of a college student shows cached grades and '
        'assignments without a request', (tester) async {
      SharedPreferences.setMockInitialValues({
        kCollegeSnapshotPrefsKey: jsonEncode(_snapshot()),
      });
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      final log = <String>[];
      final repo = CollegeRepository(apiClient: fakeApi({}, log: log), db: db);
      await tester.pumpWidget(
        _app(
          HomeScreen(
            db: db,
            userId: 'u1',
            onOpenTab: (_) {},
            isCollege: true,
            collegeRepository: repo,
            clock: () => DateTime(2026, 11, 28, 10),
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.text('Оценки колледжа'), findsOneWidget);
      expect(find.text('Средний балл'), findsOneWidget);
      expect(find.text('3 оценки · пропусков: 1'), findsOneWidget);
      expect(find.text('Разработка игр'), findsNWidgets(3));
      expect(find.text('Задания колледжа'), findsOneWidget);
      expect(find.text('Лабораторная 3'), findsOneWidget);
      expect(log, isEmpty);
      expect(tester.takeException(), isNull);

      await disposeWithDb(tester, db);
    });

    testWidgets('Home without a cached snapshot has no college block', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CollegeRepository(apiClient: fakeApi({}), db: db);
      await tester.pumpWidget(
        _app(
          HomeScreen(
            db: db,
            userId: 'u1',
            onOpenTab: (_) {},
            isCollege: true,
            collegeRepository: repo,
          ),
        ),
      );
      await _settleDb(tester);
      expect(find.text('Оценки колледжа'), findsNothing);
      expect(find.text('Задания колледжа'), findsNothing);
      await disposeWithDb(tester, db);
    });
  });

  group('N7–N10, U7', () {
    test('the event tag of a task follows the current language', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final kk = lookupAppLocalizations(const Locale('kk'));
      expect(localizedTaskContext(en, 'Событие'), 'Event');
      expect(localizedTaskContext(kk, 'Event'), 'Іс-шара');
      expect(localizedTaskContext(_ru, 'Іс-шара'), 'Событие');
      expect(localizedTaskContext(en, 'Физика'), 'Физика');
      expect(localizedTaskContext(en, null), isNull);
      // Every language of the app is covered by the known tags.
      for (final l in [_ru, en, kk]) {
        expect(kEventTaskTags, contains(l.events_taskTag));
      }
    });

    testWidgets('Kazakh tab labels fit one line on a 360 px phone', (
      tester,
    ) async {
      // Real metrics: the test font is as wide as it is tall.
      await tester.runAsync(() async {
        final loader = FontLoader('Inter');
        for (final f in ['Regular', 'Medium', 'SemiBold']) {
          final bytes = await File('assets/fonts/Inter-$f.ttf').readAsBytes();
          loader.addFont(Future.value(ByteData.view(bytes.buffer)));
        }
        await loader.load();
      });
      final kk = lookupAppLocalizations(const Locale('kk'));
      final style = AppTheme.light().navigationBarTheme.labelTextStyle!
          .resolve({WidgetState.selected})!;
      final labels = [
        kk.nav_home,
        kk.nav_schedule,
        kk.nav_tasks,
        kk.nav_grades,
        kk.nav_more,
      ];
      double width(String label, double scale) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout();
        final w = painter.width;
        painter.dispose();
        return w;
      }

      for (final screen in [360.0, 390.0]) {
        final tab = screen / 5;
        // Unscaled, «Тапсырмалар» is wider than a tab and wraps.
        expect(width(kk.nav_tasks, 1), greaterThan(tab));
        final scale = navLabelScale(labels, style, tab);
        expect(scale, lessThan(1));
        expect(scale, greaterThan(0.75));
        for (final label in labels) {
          expect(width(label, scale), lessThanOrEqualTo(tab - 4), reason: label);
        }
      }
      // Short labels are left alone.
      expect(navLabelScale(['Tasks', 'More'], style, 72), 1);
    });

    testWidgets('college sees the same events channel, without a university-only note', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'GET /events': (_) => {
          'events': [
            {
              'id': 1,
              'title': 'День открытых дверей',
              'starts_at': DateTime(2030, 1, 1).millisecondsSinceEpoch,
              'has_time': false,
            },
          ],
        },
      });
      await tester.pumpWidget(
        _app(
          EventsScreen(
            db: db,
            repository: EventsRepository(api),
            userId: 'u1',
            isCollege: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // DSVR_News is the events channel for both editions: no "university only" wording.
      expect(find.text('События'), findsOneWidget);
      expect(find.textContaining('AITU'), findsNothing);
      expect(find.byKey(const ValueKey('events_college_note')), findsNothing);

      await tester.pumpWidget(
        _app(
          EventsScreen(db: db, repository: EventsRepository(api), userId: 'u1'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('События'), findsOneWidget);
      expect(find.byKey(const ValueKey('events_college_note')), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('saving a class for another weekday moves the list there', (
      tester,
    ) async {
      _phone(tester);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db
            .into(db.subjects)
            .insert(
              SubjectsCompanion.insert(
                id: 's1',
                userId: 'u1',
                title: 'Алгебра',
                updatedAt: BigInt.one,
              ),
            );
        await db
            .into(db.lessons)
            .insert(
              LessonsCompanion.insert(
                id: 'l1',
                subjectId: 's1',
                userId: 'u1',
                // Monday 2 Nov 2026 is "today" of this test.
                dayOfWeek: 1,
                startTime: '10:00',
                endTime: '11:00',
                classroom: const Value('101'),
                updatedAt: BigInt.one,
              ),
            );
      });
      await tester.pumpWidget(
        _app(ScheduleScreen(db: db, userId: 'u1', today: DateTime(2026, 11, 2))),
      );
      await _settleDb(tester);
      expect(find.text('Понедельник, 2 ноября'), findsOneWidget);

      await tester.tap(find.text('Алгебра'));
      await tester.pumpAndSettle();
      // Weekday chips of the sheet: move the class to Wednesday.
      await tester.tap(find.text('Ср').last);
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await _settleDb(tester);
      await tester.pumpAndSettle();

      expect(find.text('Среда, 4 ноября'), findsOneWidget);
      expect(find.text('Пара сохранена'), findsOneWidget);
      expect(find.text('Алгебра'), findsOneWidget);

      await disposeWithDb(tester, db);
    });
  });
}
