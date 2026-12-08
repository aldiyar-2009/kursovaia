import 'package:studyplan/features/calendar/data/models/academic_event.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

/// «График учебного процесса Колледжа ТОО "Astana IT University" на
/// 2026-2027 учебный год» (reference data, not user data). Dates and names
/// are taken from the college's document as is; both bounds are inclusive.

/// Section of the schedule a group studies by.
enum CollegeTrack {
  /// «I курс».
  firstYear,

  /// «БҚ2611, БҚ2612, ПО2613, ПО2614 (на базе 11 класса)».
  afterGrade11,

  /// «II курс».
  secondYear,

  /// «III курс, ПО2511».
  thirdYear,
}

enum CollegePeriodKind {
  semester1,
  semester2,
  midterm1,
  midterm2,
  midterm3,
  creditWeek,
  holidays,
  examSession,
  productionTraining,
  introPractice,
  productionPractice,
  preDiplomaPractice,
  diplomaDesign,
  diplomaDefence,
}

extension CollegePeriodKindRules on CollegePeriodKind {
  bool get isSemester =>
      this == CollegePeriodKind.semester1 ||
      this == CollegePeriodKind.semester2;

  /// Midterm weeks run during ordinary classes.
  bool get isMidterm =>
      this == CollegePeriodKind.midterm1 ||
      this == CollegePeriodKind.midterm2 ||
      this == CollegePeriodKind.midterm3;

  /// A period that by itself explains why a day has no classes of the
  /// ordinary timetable (practice, session, holidays, …).
  bool get explainsNoClasses => !isSemester && !isMidterm;

  /// Production training is taught by its own timetable: when the files on
  /// the server have no sheet for it, that timetable is «not published».
  bool get hasOwnTimetable => this == CollegePeriodKind.productionTraining;

  AcademicCategory get category => switch (this) {
    CollegePeriodKind.semester1 ||
    CollegePeriodKind.semester2 => AcademicCategory.study,
    CollegePeriodKind.midterm1 ||
    CollegePeriodKind.midterm2 ||
    CollegePeriodKind.midterm3 => AcademicCategory.control,
    CollegePeriodKind.creditWeek ||
    CollegePeriodKind.examSession ||
    CollegePeriodKind.diplomaDefence => AcademicCategory.session,
    CollegePeriodKind.holidays => AcademicCategory.holidays,
    CollegePeriodKind.productionTraining ||
    CollegePeriodKind.introPractice ||
    CollegePeriodKind.productionPractice ||
    CollegePeriodKind.preDiplomaPractice ||
    CollegePeriodKind.diplomaDesign => AcademicCategory.practice,
  };

  String title(AppLocalizations l10n) => switch (this) {
    CollegePeriodKind.semester1 => l10n.college_calSemester1,
    CollegePeriodKind.semester2 => l10n.college_calSemester2,
    CollegePeriodKind.midterm1 => l10n.college_calMidterm1,
    CollegePeriodKind.midterm2 => l10n.college_calMidterm2,
    CollegePeriodKind.midterm3 => l10n.college_calMidterm3,
    CollegePeriodKind.creditWeek => l10n.college_calCreditWeek,
    CollegePeriodKind.holidays => l10n.college_calHolidaysPeriod,
    CollegePeriodKind.examSession => l10n.college_calExamSession,
    CollegePeriodKind.productionTraining => l10n.college_calProductionTraining,
    CollegePeriodKind.introPractice => l10n.college_calIntroPractice,
    CollegePeriodKind.productionPractice => l10n.college_calProductionPractice,
    CollegePeriodKind.preDiplomaPractice => l10n.college_calPreDiplomaPractice,
    CollegePeriodKind.diplomaDesign => l10n.college_calDiplomaDesign,
    CollegePeriodKind.diplomaDefence => l10n.college_calDiplomaDefence,
  };
}

String collegeTrackTitle(CollegeTrack track, AppLocalizations l10n) =>
    switch (track) {
      CollegeTrack.firstYear => l10n.college_calTrackFirst,
      CollegeTrack.afterGrade11 => l10n.college_calTrackGrade11,
      CollegeTrack.secondYear => l10n.college_calTrackSecond,
      CollegeTrack.thirdYear => l10n.college_calTrackThird,
    };

class CollegePeriod {
  final CollegePeriodKind kind;
  final DateTime start;

  /// Last day, inclusive.
  final DateTime end;

  const CollegePeriod(this.kind, this.start, this.end);

  bool contains(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(start) && !d.isAfter(end);
  }
}

CollegePeriod _p(CollegePeriodKind kind, List<int> from, List<int> to) =>
    CollegePeriod(
      kind,
      DateTime(from[0], from[1], from[2]),
      DateTime(to[0], to[1], to[2]),
    );

/// The schedule of 2026-2027, section by section, in the order of the
/// document.
final Map<CollegeTrack, List<CollegePeriod>> kCollegeCalendar2026 = {
  CollegeTrack.firstYear: [
    _p(CollegePeriodKind.semester1, [2026, 9, 1], [2027, 2, 15]),
    _p(CollegePeriodKind.midterm1, [2026, 11, 17], [2026, 11, 23]),
    _p(CollegePeriodKind.midterm2, [2027, 2, 2], [2027, 2, 8]),
    _p(CollegePeriodKind.creditWeek, [2027, 2, 9], [2027, 2, 15]),
    _p(CollegePeriodKind.holidays, [2027, 2, 16], [2027, 3, 1]),
    _p(CollegePeriodKind.semester2, [2027, 3, 2], [2027, 6, 28]),
    _p(CollegePeriodKind.midterm3, [2027, 5, 18], [2027, 5, 24]),
    _p(CollegePeriodKind.examSession, [2027, 6, 1], [2027, 6, 14]),
    _p(CollegePeriodKind.introPractice, [2027, 6, 15], [2027, 6, 28]),
    _p(CollegePeriodKind.holidays, [2027, 6, 29], [2027, 8, 31]),
  ],
  CollegeTrack.afterGrade11: [
    _p(CollegePeriodKind.semester1, [2026, 9, 1], [2026, 12, 28]),
    _p(CollegePeriodKind.productionTraining, [2026, 11, 10], [2026, 12, 7]),
    _p(CollegePeriodKind.introPractice, [2026, 12, 8], [2026, 12, 21]),
    _p(CollegePeriodKind.examSession, [2026, 12, 22], [2026, 12, 28]),
    _p(CollegePeriodKind.holidays, [2026, 12, 29], [2027, 1, 11]),
    _p(CollegePeriodKind.semester2, [2027, 1, 12], [2027, 6, 28]),
    _p(CollegePeriodKind.productionTraining, [2027, 4, 6], [2027, 5, 10]),
    _p(CollegePeriodKind.examSession, [2027, 5, 11], [2027, 5, 17]),
    _p(CollegePeriodKind.productionPractice, [2027, 5, 18], [2027, 6, 28]),
    _p(CollegePeriodKind.holidays, [2027, 6, 29], [2027, 8, 31]),
  ],
  CollegeTrack.secondYear: [
    _p(CollegePeriodKind.semester1, [2026, 9, 1], [2026, 12, 28]),
    _p(CollegePeriodKind.productionTraining, [2026, 11, 24], [2026, 12, 21]),
    _p(CollegePeriodKind.examSession, [2026, 12, 22], [2026, 12, 28]),
    _p(CollegePeriodKind.holidays, [2026, 12, 29], [2027, 1, 11]),
    _p(CollegePeriodKind.semester2, [2027, 1, 12], [2027, 6, 28]),
    _p(CollegePeriodKind.productionTraining, [2027, 4, 6], [2027, 5, 10]),
    _p(CollegePeriodKind.examSession, [2027, 5, 11], [2027, 5, 17]),
    _p(CollegePeriodKind.productionPractice, [2027, 5, 18], [2027, 6, 28]),
    _p(CollegePeriodKind.holidays, [2027, 6, 29], [2027, 8, 31]),
  ],
  CollegeTrack.thirdYear: [
    _p(CollegePeriodKind.semester1, [2026, 9, 1], [2026, 12, 7]),
    _p(CollegePeriodKind.productionTraining, [2026, 10, 13], [2026, 11, 9]),
    _p(CollegePeriodKind.productionPractice, [2026, 11, 10], [2026, 12, 7]),
    _p(CollegePeriodKind.holidays, [2026, 12, 8], [2026, 12, 21]),
    _p(CollegePeriodKind.semester2, [2026, 12, 22], [2027, 4, 26]),
    _p(CollegePeriodKind.productionTraining, [2027, 2, 2], [2027, 3, 10]),
    _p(CollegePeriodKind.examSession, [2027, 3, 11], [2027, 3, 16]),
    _p(CollegePeriodKind.productionPractice, [2027, 3, 17], [2027, 4, 27]),
    _p(CollegePeriodKind.preDiplomaPractice, [2027, 4, 28], [2027, 5, 25]),
    _p(CollegePeriodKind.diplomaDesign, [2027, 5, 26], [2027, 6, 22]),
    _p(CollegePeriodKind.diplomaDefence, [2027, 6, 23], [2027, 6, 28]),
  ],
};

/// Groups that have a section of their own regardless of the intake year.
const _grade11Groups = {'БК2611', 'БК2612', 'ПО2613', 'ПО2614'};
const _thirdYearGroups = {'ПО2511'};

/// Section of the 2026-2027 schedule for a group name such as «ПО2501».
///
/// The two digits after the letters are the intake year: 26 → I курс,
/// 25 → II курс, 24 → III курс; БҚ2611, БҚ2612, ПО2613, ПО2614 and ПО2511
/// have sections of their own. Null when the name is not recognized: the
/// calendar then asks for the section instead of guessing.
CollegeTrack? collegeTrackOf(String? group) {
  if (group == null) return null;
  final name = group
      .replaceAll(RegExp(r'\s+'), '')
      .toUpperCase()
      // «БҚ» is sometimes typed with a plain «К».
      .replaceAll('Қ', 'К');
  final match = RegExp(r'^[^\d]+(\d{2})\d{2}$').firstMatch(name);
  if (match == null) return null;
  if (_grade11Groups.contains(name)) return CollegeTrack.afterGrade11;
  if (_thirdYearGroups.contains(name)) return CollegeTrack.thirdYear;
  return switch (match.group(1)) {
    '26' => CollegeTrack.firstYear,
    '25' => CollegeTrack.secondYear,
    '24' => CollegeTrack.thirdYear,
    _ => null,
  };
}

/// The period of [track] that explains why [day] has no ordinary classes
/// (practice, production training, session, holidays, …); null on a study
/// day of a semester and outside the schedule.
CollegePeriod? collegeOffPeriodOn(CollegeTrack? track, DateTime day) {
  if (track == null) return null;
  for (final p in kCollegeCalendar2026[track]!) {
    if (p.kind.explainsNoClasses && p.contains(day)) return p;
  }
  return null;
}

/// Why a day without classes has none, according to the schedule.
class CollegeGap {
  final CollegePeriod period;

  /// The period is taught by its own timetable, and the server has none for
  /// these dates.
  final bool unpublished;

  const CollegeGap(this.period, {required this.unpublished});
}

/// Explanation for a day of [track] on which the timetable shows nothing.
///
/// [covered] — the imported timetable is in force on that day (so an empty
/// day of production training is just a free day). Null when the schedule
/// does not explain the absence of classes.
CollegeGap? collegeGapOn(
  CollegeTrack? track,
  DateTime day, {
  required bool covered,
}) {
  final period = collegeOffPeriodOn(track, day);
  if (period == null) return null;
  if (period.kind.hasOwnTimetable) {
    return covered ? null : CollegeGap(period, unpublished: true);
  }
  return CollegeGap(period, unpublished: false);
}

/// Public holiday of the schedule; a one-day holiday has [end] == [start].
class CollegeHoliday {
  /// 1..12, selects the localized name.
  final int number;
  final DateTime start;
  final DateTime end;

  /// «предположительно» in the document.
  final bool tentative;

  const CollegeHoliday(
    this.number,
    this.start,
    this.end, {
    this.tentative = false,
  });

  bool contains(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  String title(AppLocalizations l10n) => switch (number) {
    1 => l10n.college_calHoliday1,
    2 => l10n.college_calHoliday2,
    3 => l10n.college_calHoliday3,
    4 => l10n.college_calHoliday4,
    5 => l10n.college_calHoliday5,
    6 => l10n.college_calHoliday6,
    7 => l10n.college_calHoliday7,
    8 => l10n.college_calHoliday8,
    9 => l10n.college_calHoliday9,
    10 => l10n.college_calHoliday10,
    11 => l10n.college_calHoliday11,
    _ => l10n.college_calHoliday12,
  };
}

CollegeHoliday _h(int n, List<int> from, [List<int>? to, bool tentative = false]) {
  final start = DateTime(from[0], from[1], from[2]);
  return CollegeHoliday(
    n,
    start,
    to == null ? start : DateTime(to[0], to[1], to[2]),
    tentative: tentative,
  );
}

/// «Праздничные дни 2026–2027» of the same document.
final List<CollegeHoliday> kCollegeHolidays2026 = [
  _h(1, [2026, 10, 25]),
  _h(2, [2026, 12, 16]),
  _h(3, [2027, 1, 1], [2027, 1, 2]),
  _h(4, [2027, 1, 7]),
  _h(5, [2027, 3, 8]),
  _h(6, [2027, 3, 15]),
  _h(7, [2027, 3, 21], [2027, 3, 23]),
  _h(8, [2027, 5, 1]),
  _h(9, [2027, 5, 7]),
  _h(10, [2027, 5, 9]),
  _h(11, [2027, 5, 16], null, true),
  _h(12, [2027, 7, 6]),
];

/// Device preference: the section chosen by hand when the group name does
/// not tell it.
const kCollegeTrackPrefsKey = 'college.calendar_track';

CollegeTrack? collegeTrackFromName(String? name) {
  for (final t in CollegeTrack.values) {
    if (t.name == name) return t;
  }
  return null;
}
