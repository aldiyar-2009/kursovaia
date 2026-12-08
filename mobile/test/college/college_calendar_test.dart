// College schedule of the academic year 2026-2027: group → section, period
// by date, what the Schedule tab and Home say outside a study period, the
// calendar and the campus map in the college edition.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/settings/app_settings.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/features/calendar/data/college_calendar.dart';
import 'package:studyplan/features/calendar/presentation/screens/academic_calendar_screen.dart'
    show formatDateRange;
import 'package:studyplan/features/calendar/presentation/screens/college_calendar_view.dart';
import 'package:studyplan/features/college/data/college_models.dart';
import 'package:studyplan/features/college/data/college_repository.dart';
import 'package:studyplan/features/home/presentation/screens/home_screen.dart';
import 'package:studyplan/features/main_shell/data/session_cleanup.dart';
import 'package:studyplan/features/main_shell/presentation/screens/main_shell_screen.dart';
import 'package:studyplan/features/schedule/presentation/screens/schedule_screen.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

import '../core/fake_sync_repository.dart';
import '../group/group_test_utils.dart' show fakeApi, offline, disposeWithDb;

final _ru = lookupAppLocalizations(const Locale('ru'));

/// Mon–Fri classes valid in the given periods, as the server sends them.
List<CollegeLesson> _timetable(List<(String, String, String)> periods) => [
  for (final (from, to, subject) in periods)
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

/// Sheets «3 курс» of both files (manifest.json).
List<CollegeLesson> _thirdYear() => _timetable([
  ('2026-09-01', '2026-10-12', 'Теория'),
  ('2026-10-13', '2026-11-09', 'Производственное обучение'),
]);

/// Sheet «2 курс»: nothing after 23 November.
List<CollegeLesson> _secondYear() =>
    _timetable([('2026-09-01', '2026-11-23', 'Теория')]);

Widget _app(Widget home) => MaterialApp(
  theme: AppTheme.light(),
  locale: const Locale('ru'),
  supportedLocales: kSupportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

void _screen(WidgetTester tester, [Size size = const Size(390, 844)]) {
  tester.view.physicalSize = size;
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

Future<AppDatabase> _dbWith(
  WidgetTester tester,
  String group,
  List<CollegeLesson> lessons,
) async {
  final db = AppDatabase(NativeDatabase.memory());
  await tester.runAsync(() => applyTimetable(db, 'u1', group, lessons));
  return db;
}

void main() {
  setUpAll(() => initializeDateFormatting('ru'));

  group('group → section of the schedule', () {
    test('intake year gives the course', () {
      expect(collegeTrackOf('ПО2601'), CollegeTrack.firstYear);
      expect(collegeTrackOf('ПО2501'), CollegeTrack.secondYear);
      expect(collegeTrackOf('БҚ2503'), CollegeTrack.secondYear);
      expect(collegeTrackOf('ВТ2510'), CollegeTrack.secondYear);
      expect(collegeTrackOf('ПО2406'), CollegeTrack.thirdYear);
      expect(collegeTrackOf('БҚ2409'), CollegeTrack.thirdYear);
    });

    test('groups with a section of their own', () {
      for (final g in ['БҚ2611', 'БҚ2612', 'ПО2613', 'ПО2614']) {
        expect(collegeTrackOf(g), CollegeTrack.afterGrade11, reason: g);
      }
      // The neighbours are ordinary first-year groups.
      expect(collegeTrackOf('БҚ2610'), CollegeTrack.firstYear);
      expect(collegeTrackOf('ПО2611'), CollegeTrack.firstYear);
      expect(collegeTrackOf('ПО2615'), CollegeTrack.firstYear);
      // ПО2511 studies by «III курс, ПО2511», not by «II курс».
      expect(collegeTrackOf('ПО2511'), CollegeTrack.thirdYear);
    });

    test('spelling of the name does not matter', () {
      expect(collegeTrackOf(' по 2501 '), CollegeTrack.secondYear);
      expect(collegeTrackOf('бқ2611'), CollegeTrack.afterGrade11);
      expect(collegeTrackOf('БК2612'), CollegeTrack.afterGrade11);
    });

    test('an unknown group is not guessed', () {
      for (final g in [null, '', 'ПО2301', 'ПО2701', 'ПО25', '2501', 'ПО250А', 'IT-2305']) {
        expect(collegeTrackOf(g), isNull, reason: '$g');
      }
    });

    test('every group of the timetable files has a section', () {
      const second = ['ПО2501', 'ПО2502', 'БҚ2503', 'БҚ2504', 'БҚ2505', 'ПО2506', 'ПО2507', 'ПО2508', 'ПО2509', 'ВТ2510'];
      const third = ['ПО2403', 'ПО2406', 'ПО2407', 'ПО2408', 'ПО2410', 'ПО2401', 'ПО2402', 'БҚ2404', 'БҚ2405', 'БҚ2409', 'ПО2511'];
      for (final g in second) {
        expect(collegeTrackOf(g), CollegeTrack.secondYear, reason: g);
      }
      for (final g in third) {
        expect(collegeTrackOf(g), CollegeTrack.thirdYear, reason: g);
      }
    });
  });

  group('period by date (both bounds inclusive)', () {
    CollegePeriodKind? off(CollegeTrack t, int y, int m, int d) =>
        collegeOffPeriodOn(t, DateTime(y, m, d))?.kind;

    test('III курс, ПО2511', () {
      const t = CollegeTrack.thirdYear;
      expect(off(t, 2026, 10, 12), isNull); // theory
      expect(off(t, 2026, 10, 13), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 11, 9), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 11, 10), CollegePeriodKind.productionPractice);
      expect(off(t, 2026, 12, 7), CollegePeriodKind.productionPractice);
      expect(off(t, 2026, 12, 8), CollegePeriodKind.holidays);
      expect(off(t, 2026, 12, 21), CollegePeriodKind.holidays);
      expect(off(t, 2026, 12, 22), isNull); // II семестр
      expect(off(t, 2027, 3, 11), CollegePeriodKind.examSession);
      expect(off(t, 2027, 3, 16), CollegePeriodKind.examSession);
      expect(off(t, 2027, 4, 27), CollegePeriodKind.productionPractice);
      expect(off(t, 2027, 4, 28), CollegePeriodKind.preDiplomaPractice);
      expect(off(t, 2027, 5, 26), CollegePeriodKind.diplomaDesign);
      expect(off(t, 2027, 6, 23), CollegePeriodKind.diplomaDefence);
      expect(off(t, 2027, 6, 28), CollegePeriodKind.diplomaDefence);
      expect(off(t, 2027, 6, 29), isNull); // after the schedule
    });

    test('II курс', () {
      const t = CollegeTrack.secondYear;
      expect(off(t, 2026, 11, 23), isNull);
      expect(off(t, 2026, 11, 24), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 12, 21), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 12, 22), CollegePeriodKind.examSession);
      expect(off(t, 2026, 12, 28), CollegePeriodKind.examSession);
      expect(off(t, 2026, 12, 29), CollegePeriodKind.holidays);
      expect(off(t, 2027, 1, 11), CollegePeriodKind.holidays);
      expect(off(t, 2027, 1, 12), isNull);
      expect(off(t, 2027, 5, 18), CollegePeriodKind.productionPractice);
      expect(off(t, 2027, 8, 31), CollegePeriodKind.holidays);
    });

    test('groups after grade 11', () {
      const t = CollegeTrack.afterGrade11;
      expect(off(t, 2026, 11, 9), isNull);
      expect(off(t, 2026, 11, 10), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 12, 7), CollegePeriodKind.productionTraining);
      expect(off(t, 2026, 12, 8), CollegePeriodKind.introPractice);
      expect(off(t, 2026, 12, 21), CollegePeriodKind.introPractice);
      expect(off(t, 2026, 12, 22), CollegePeriodKind.examSession);
    });

    test('I курс: midterm weeks are study days', () {
      const t = CollegeTrack.firstYear;
      expect(off(t, 2026, 11, 17), isNull); // 1 рубежная неделя
      expect(off(t, 2026, 11, 28), isNull);
      expect(off(t, 2027, 2, 9), CollegePeriodKind.creditWeek);
      expect(off(t, 2027, 2, 15), CollegePeriodKind.creditWeek);
      expect(off(t, 2027, 2, 16), CollegePeriodKind.holidays);
      expect(off(t, 2027, 3, 1), CollegePeriodKind.holidays);
      expect(off(t, 2027, 3, 2), isNull);
      expect(off(t, 2027, 6, 1), CollegePeriodKind.examSession);
      expect(off(t, 2027, 6, 15), CollegePeriodKind.introPractice);
    });

    test('the sections have the periods of the document', () {
      expect(kCollegeCalendar2026[CollegeTrack.firstYear], hasLength(10));
      expect(kCollegeCalendar2026[CollegeTrack.afterGrade11], hasLength(10));
      expect(kCollegeCalendar2026[CollegeTrack.secondYear], hasLength(9));
      expect(kCollegeCalendar2026[CollegeTrack.thirdYear], hasLength(11));
      for (final periods in kCollegeCalendar2026.values) {
        for (final p in periods) {
          expect(p.end.isBefore(p.start), isFalse);
        }
      }
      final first = kCollegeCalendar2026[CollegeTrack.firstYear]!.first;
      expect(first.contains(DateTime(2026, 9, 1)), isTrue);
      expect(first.contains(DateTime(2027, 2, 15, 23, 59)), isTrue);
      expect(first.contains(DateTime(2026, 8, 31)), isFalse);
      expect(first.contains(DateTime(2027, 2, 16)), isFalse);
    });

    test('holidays', () {
      expect(kCollegeHolidays2026, hasLength(12));
      final nauryz = kCollegeHolidays2026[6];
      expect(nauryz.contains(DateTime(2027, 3, 21)), isTrue);
      expect(nauryz.contains(DateTime(2027, 3, 23)), isTrue);
      expect(nauryz.contains(DateTime(2027, 3, 24)), isFalse);
      expect(
        kCollegeHolidays2026.where((h) => h.tentative).map((h) => h.title(_ru)),
        ['Курбан айт'],
      );
      expect(formatDateRange(DateTime(2026, 10, 25), DateTime(2026, 10, 25), 'ru'), '25 октября 2026');
      expect(formatDateRange(DateTime(2027, 1, 1), DateTime(2027, 1, 2), 'ru'), '1–2 января 2027');
    });

    test('production training without a timetable is «not published»', () {
      final day = DateTime(2026, 11, 28);
      final gap = collegeGapOn(CollegeTrack.secondYear, day, covered: false)!;
      expect(gap.period.kind, CollegePeriodKind.productionTraining);
      expect(gap.unpublished, isTrue);
      // With a timetable in force an empty day is just a free day.
      expect(collegeGapOn(CollegeTrack.secondYear, day, covered: true), isNull);
      // Practice has no timetable at all.
      final practice = collegeGapOn(CollegeTrack.thirdYear, day, covered: false)!;
      expect(practice.unpublished, isFalse);
      expect(collegeGapOn(CollegeTrack.thirdYear, day, covered: true), isNotNull);
      expect(collegeGapOn(null, day, covered: false), isNull);
      expect(collegeGapOn(CollegeTrack.firstYear, day, covered: false), isNull);
    });
  });

  group('texts', () {
    test('message after loading the timetable follows the schedule', () {
      final third = TimetableImport.of(_thirdYear());
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', third, DateTime(2026, 11, 28), track: CollegeTrack.thirdYear),
        'Расписание группы ПО2406 загружено: 10 пар. '
        'Производственная практика до 7 декабря (по графику учебного процесса)',
      );
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', third, DateTime(2026, 12, 10), track: CollegeTrack.thirdYear),
        'Расписание группы ПО2406 загружено: 10 пар. '
        'Каникулы до 21 декабря (по графику учебного процесса)',
      );
      // Production training with its sheet loaded: an ordinary success.
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', third, DateTime(2026, 10, 20), track: CollegeTrack.thirdYear),
        'Расписание группы ПО2406 загружено: 10 пар',
      );
      final second = TimetableImport.of(_secondYear());
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2501', second, DateTime(2026, 11, 28), track: CollegeTrack.secondYear),
        'Расписание группы ПО2501 загружено: 5 пар. '
        'Производственное обучение до 21 декабря (по графику учебного процесса). '
        'Расписание на этот период не опубликовано.',
      );
      // The schedule does not explain a semester day without a timetable.
      expect(
        timetableImportMessage(_ru, 'ru', 'ПО2406', third, DateTime(2026, 12, 23), track: CollegeTrack.thirdYear),
        'Расписание группы ПО2406 действовало до 9 ноября. '
        'Новое ещё не загружено на сервер',
      );
    });

    test('sign-out says that the device copy is removed', () {
      expect(_ru.profile_logoutMessage, contains('удалены с этого устройства'));
      expect(_ru.profile_logoutMessage, isNot(contains('сохранятся')));
      expect(kSessionPrefsKeys, contains(kCollegeTrackPrefsKey));
    });
  });

  group('Schedule tab', () {
    testWidgets('III курс on 28 November: practice, then holidays, then a '
        'semester the schedule does not explain', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2406', _thirdYear());
      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            today: DateTime(2026, 11, 28),
            onImportTimetable: () {},
            collegeGroup: 'ПО2406',
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.byKey(const ValueKey('schedule-college-period')), findsOneWidget);
      expect(find.text('Производственная практика до 7 декабря'), findsOneWidget);
      expect(
        find.text('По графику учебного процесса: 10 ноября – 7 декабря 2026.'),
        findsOneWidget,
      );
      expect(find.textContaining('ещё не загружено'), findsNothing);
      expect(find.textContaining('Расписание закончилось'), findsNothing);
      expect(find.textContaining('не опубликовано'), findsNothing);
      expect(find.text('В этот день пар нет'), findsNothing);

      // Two weeks later: holidays.
      await tester.tap(find.byTooltip('Следующая неделя'));
      await tester.pump();
      await tester.tap(find.byTooltip('Следующая неделя'));
      await tester.pump();
      expect(find.text('Каникулы до 21 декабря'), findsOneWidget);
      expect(
        find.text('По графику учебного процесса: 8–21 декабря 2026.'),
        findsOneWidget,
      );

      // 26 December is the second semester: no sheet and no explanation in
      // the schedule, so the old wording stays.
      await tester.tap(find.byTooltip('Следующая неделя'));
      await tester.pump();
      await tester.tap(find.byTooltip('Следующая неделя'));
      await tester.pump();
      expect(find.byKey(const ValueKey('schedule-college-period')), findsNothing);
      expect(find.text('Расписание закончилось 9 ноября'), findsOneWidget);
      expect(find.textContaining('ещё не загружено на сервер'), findsOneWidget);

      // The way back to the last week with classes is kept.
      await tester.tap(find.text('Сегодня'));
      await tester.pump();
      await tester.tap(find.text('Показать последнюю неделю с парами'));
      await tester.pump();
      expect(find.text('9 ноября – 15 ноября'), findsOneWidget);
      expect(find.text('Производственное обучение'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-college-period')), findsNothing);

      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('demo group ПО2501 on 28 November: production training '
        'whose timetable is not published', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2501', _secondYear());
      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            today: DateTime(2026, 11, 28),
            onImportTimetable: () {},
            collegeGroup: 'ПО2501',
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.text('Производственное обучение до 21 декабря'), findsOneWidget);
      expect(
        find.text(
          'По графику учебного процесса: 24 ноября – 21 декабря 2026. '
          'Расписание на этот период не опубликовано.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('ещё не загружено'), findsNothing);
      expect(find.textContaining('Расписание закончилось'), findsNothing);
      expect(find.text('Показать последнюю неделю с парами'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('a free day of production training that has a timetable is '
        'just a free day', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2406', _thirdYear());
      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            // Sunday inside 13 October – 9 November.
            today: DateTime(2026, 11, 8),
            onImportTimetable: () {},
            collegeGroup: 'ПО2406',
          ),
        ),
      );
      await _settleDb(tester);
      expect(find.text('В этот день пар нет'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-college-period')), findsNothing);
      await disposeWithDb(tester, db);
    });

    testWidgets('college calendar: section of the group, current periods, '
        'holidays', (tester) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester, const Size(390, 2600));
      final db = await _dbWith(tester, 'ПО2501', _secondYear());
      await tester.pumpWidget(
        _app(
          ScheduleScreen(
            db: db,
            userId: 'u1',
            today: DateTime(2026, 11, 28),
            onImportTimetable: () {},
            collegeGroup: 'ПО2501',
          ),
        ),
      );
      await _settleDb(tester);

      expect(find.byKey(const ValueKey('schedule-mode-toggle')), findsOneWidget);
      await tester.tap(find.text('Календарь'));
      await tester.pump();

      expect(find.text('График учебного процесса 2026–2027'), findsOneWidget);
      expect(find.text('Группа ПО2501 · II курс'), findsOneWidget);
      expect(find.byKey(const ValueKey('college-cal-chooser')), findsNothing);
      // AITU's university calendar is not shown to the college.
      expect(find.text('2026/2027 учебный год'), findsNothing);
      expect(find.text('I семестр'), findsOneWidget);
      expect(find.text('1 сентября – 28 декабря 2026'), findsOneWidget);
      expect(find.text('Производственное обучение'), findsNWidgets(2));
      expect(find.text('24 ноября – 21 декабря 2026'), findsOneWidget);
      expect(find.text('Экзаменационная сессия'), findsNWidgets(2));
      expect(find.text('Производственная практика'), findsOneWidget);
      expect(find.text('29 июня – 31 августа 2027'), findsOneWidget);
      // I семестр and производственное обучение contain 28 November.
      expect(find.text('Сейчас'), findsNWidgets(2));

      expect(find.text('Праздничные дни 2026–2027'), findsOneWidget);
      expect(
        find.text('В случае совпадения с выходными возможен перенос.'),
        findsOneWidget,
      );
      expect(find.text('День Независимости'), findsOneWidget);
      expect(find.text('16 декабря 2026'), findsOneWidget);
      expect(find.text('Наурыз мейрамы'), findsOneWidget);
      expect(find.text('21–23 марта 2027'), findsOneWidget);
      expect(find.text('Курбан айт'), findsOneWidget);
      expect(find.text('предположительно'), findsOneWidget);
      expect(find.text('День Столицы'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('an unrecognized group chooses the section; nothing is '
        'guessed', (tester) async {
      _screen(tester, const Size(390, 2600));
      CollegeTrack? chosen;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => CollegeCalendarView(
                today: DateTime(2026, 11, 28),
                group: 'IT-2305',
                chosenTrack: chosen,
                onTrackChosen: (t) => setState(() => chosen = t),
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('Группы IT-2305 нет в графике. Выберите раздел графика'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('college-cal-chooser')), findsOneWidget);
      expect(find.byKey(const ValueKey('college-cal-periods')), findsNothing);
      expect(find.text('I семестр'), findsNothing);
      // Holidays do not depend on the section.
      expect(find.text('День Республики'), findsOneWidget);

      await tester.tap(find.text('III курс, ПО2511'));
      await tester.pump();
      expect(chosen, CollegeTrack.thirdYear);
      expect(find.byKey(const ValueKey('college-cal-periods')), findsOneWidget);
      expect(find.text('Защита дипломных проектов'), findsOneWidget);
      expect(find.text('Преддипломная практика'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no group at all: the calendar asks for the section', (
      tester,
    ) async {
      _screen(tester, const Size(390, 2600));
      await tester.pumpWidget(
        _app(Scaffold(body: CollegeCalendarView(today: DateTime(2026, 11, 28)))),
      );
      expect(
        find.text('Группа не определена. Выберите раздел графика'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('college-cal-periods')), findsNothing);
    });

    testWidgets('university edition keeps its own calendar and wording', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2406', _thirdYear());
      await tester.pumpWidget(
        _app(
          ScheduleScreen(db: db, userId: 'u1', today: DateTime(2026, 11, 28)),
        ),
      );
      await _settleDb(tester);
      // Same rows, no college schedule: the old explanation.
      expect(find.byKey(const ValueKey('schedule-college-period')), findsNothing);
      expect(find.text('Расписание закончилось 9 ноября'), findsOneWidget);

      await tester.tap(find.text('Календарь'));
      await tester.pump();
      expect(find.text('2026/2027 учебный год'), findsOneWidget);
      expect(find.text('График учебного процесса 2026–2027'), findsNothing);
      expect(find.text('Праздничные дни 2026–2027'), findsNothing);
      await disposeWithDb(tester, db);
    });
  });

  group('Home', () {
    Future<void> pumpHome(
      WidgetTester tester,
      AppDatabase db, {
      CollegeTrack? track,
      bool college = true,
    }) async {
      await tester.pumpWidget(
        _app(
          HomeScreen(
            db: db,
            userId: 'u1',
            onOpenTab: (_) {},
            isCollege: college,
            collegeTrack: track,
            clock: () => DateTime(2026, 11, 28, 10),
          ),
        ),
      );
      await _settleDb(tester);
    }

    testWidgets('one line about the current period outside study', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2406', _thirdYear());
      await pumpHome(tester, db, track: CollegeTrack.thirdYear);
      expect(find.byKey(const ValueKey('home_college_period')), findsOneWidget);
      expect(find.text('Производственная практика до 7 декабря'), findsOneWidget);
      expect(find.text('По графику учебного процесса'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('unpublished production training is said honestly', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2501', _secondYear());
      await pumpHome(tester, db, track: CollegeTrack.secondYear);
      expect(find.text('Производственное обучение до 21 декабря'), findsOneWidget);
      expect(
        find.text(
          'По графику учебного процесса. '
          'Расписание на этот период не опубликовано.',
        ),
        findsOneWidget,
      );
      await disposeWithDb(tester, db);
    });

    testWidgets('no line in a study period and in the university edition', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      _screen(tester);
      final db = await _dbWith(tester, 'ПО2601', _secondYear());
      await pumpHome(tester, db, track: CollegeTrack.firstYear);
      expect(find.byKey(const ValueKey('home_college_period')), findsNothing);
      await pumpHome(tester, db, college: false);
      expect(find.byKey(const ValueKey('home_college_period')), findsNothing);
      await disposeWithDb(tester, db);
    });
  });

  group('shell', () {
    Future<AppDatabase> pumpShell(
      WidgetTester tester,
      Map<String, dynamic> user, {
      Map<String, Object> prefs = const {},
      AppSettings? settings,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      _screen(tester, const Size(400, 2600));
      final db = AppDatabase(NativeDatabase.memory());
      final api = fakeApi({
        'GET /college/snapshot': (o) => throw offline(o),
        'GET /events': (o) => throw offline(o),
        'GET /announcements': (o) => throw offline(o),
      });
      await tester.pumpWidget(
        _app(
          MainShellScreen(
            db: db,
            apiClient: api,
            settings: settings ?? AppSettings(),
            user: user,
            onLogout: () {},
            syncRepository: FakeSyncRepository(db),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return db;
    }

    testWidgets('college: calendar of the own group and the campus map', (
      tester,
    ) async {
      final db = await pumpShell(
        tester,
        const {'id': 'u1', 'name': 'Студент', 'edition': 'college', 'sn_group': 'ПО2511'},
        prefs: {kCollegeGroupPrefsKey: 'ПО2511'},
      );
      await tester.tap(find.text('Расписание'));
      await tester.pump();
      // No timetable rows yet: the calendar is still one tap away.
      await tester.tap(find.text('Календарь'));
      await tester.pump();
      expect(find.text('Группа ПО2511 · III курс, ПО2511'), findsOneWidget);
      expect(find.text('Дипломное проектирование'), findsOneWidget);

      await tester.tap(find.text('Ещё'));
      await tester.pump();
      expect(find.byKey(const ValueKey('more_campus_map')), findsOneWidget);
      expect(find.text('Карта AITU'), findsOneWidget);
      expect(find.byKey(const ValueKey('more_lms_import')), findsNothing);
      expect(tester.takeException(), isNull);
      await disposeWithDb(tester, db);
    });

    testWidgets('college group outside the schedule: the chosen section is '
        'remembered on the device', (tester) async {
      final db = await pumpShell(
        tester,
        const {'id': 'u1', 'name': 'Студент', 'edition': 'college', 'sn_group': 'IT-2305'},
        prefs: {kCollegeGroupPrefsKey: 'IT-2305'},
      );
      await tester.tap(find.text('Расписание'));
      await tester.pump();
      await tester.tap(find.text('Календарь'));
      await tester.pump();
      expect(find.byKey(const ValueKey('college-cal-periods')), findsNothing);
      await tester.tap(find.text('II курс'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('college-cal-periods')), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kCollegeTrackPrefsKey), 'secondYear');
      await disposeWithDb(tester, db);
    });

    testWidgets('university: campus map and its calendar are unchanged', (
      tester,
    ) async {
      final db = await pumpShell(
        tester,
        const {'id': 'u1', 'name': 'Студент', 'email': 'u@example.com'},
      );
      await tester.tap(find.text('Расписание'));
      await tester.pump();
      expect(find.byKey(const ValueKey('schedule-mode-toggle')), findsOneWidget);

      await tester.tap(find.text('Ещё'));
      await tester.pump();
      expect(find.byKey(const ValueKey('more_campus_map')), findsOneWidget);
      expect(find.byKey(const ValueKey('more_lms_import')), findsOneWidget);
      await disposeWithDb(tester, db);
    });
  });
}
