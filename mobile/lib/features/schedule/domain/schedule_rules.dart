import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/utils/date_util.dart';

/// `YYYY-MM-DD` of a calendar day, the format of `lessons.specific_date`,
/// `valid_from` and `valid_to`.
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

String _two(int v) => v.toString().padLeft(2, '0');

/// Midnight of [d] in local time.
DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Monday of the week that contains [d].
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// `HH:mm` → minutes since midnight; unparsable values sort last.
int minutesOf(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return 24 * 60;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return 24 * 60;
  return h * 60 + m;
}

/// Minutes since midnight → `HH:mm`.
String hhmm(int minutes) => '${_two(minutes ~/ 60 % 24)}:${_two(minutes % 60)}';

/// Whether a manual [lesson] takes place on [day].
///
/// A lesson with `specificDate` occurs only on that date. Otherwise it repeats
/// on its weekday, limited by week parity (`isEvenWeek`, null = every week)
/// and the optional `validFrom` / `validTo` range. Deleted and cancelled
/// lessons never occur.
bool lessonOccursOn(Lesson lesson, DateTime day, {DateTime? semesterStart}) {
  if (lesson.isDeleted || lesson.isCancelled) return false;
  final key = dateKey(day);
  final specific = lesson.specificDate;
  if (specific != null && specific.isNotEmpty) return specific == key;
  if (lesson.dayOfWeek != day.weekday) return false;
  final parity = lesson.isEvenWeek;
  if (parity != null &&
      DateUtil.isEvenWeek(day, semesterStart: semesterStart) != parity) {
    return false;
  }
  final from = lesson.validFrom;
  if (from != null && from.isNotEmpty && key.compareTo(from) < 0) return false;
  final to = lesson.validTo;
  if (to != null && to.isNotEmpty && key.compareTo(to) > 0) return false;
  return true;
}

/// One row of the day list: a manual lesson or an LMS class session.
class ScheduleEntry {
  final int startMinutes;
  final String start;

  /// Null for LMS sessions without a duration.
  final String? end;
  final String? subjectId;
  final Lesson? lesson;
  final LmsEvent? lmsEvent;

  const ScheduleEntry._({
    required this.startMinutes,
    required this.start,
    required this.end,
    this.subjectId,
    this.lesson,
    this.lmsEvent,
  });

  bool get isLms => lmsEvent != null;

  factory ScheduleEntry.lesson(Lesson l) => ScheduleEntry._(
        startMinutes: minutesOf(l.startTime),
        start: l.startTime,
        end: l.endTime,
        subjectId: l.subjectId,
        lesson: l,
      );

  factory ScheduleEntry.lms(LmsEvent e) {
    final startsAt = DateTime.fromMillisecondsSinceEpoch(e.startsAt.toInt());
    final startMin = startsAt.hour * 60 + startsAt.minute;
    final duration = e.durationMin;
    return ScheduleEntry._(
      startMinutes: startMin,
      start: hhmm(startMin),
      end: duration == null || duration <= 0 ? null : hhmm(startMin + duration),
      lmsEvent: e,
    );
  }
}

/// Manual lessons occurring on [day] plus LMS class sessions starting that
/// day, sorted by start time (manual first on ties).
List<ScheduleEntry> entriesForDay(
  DateTime day, {
  required List<Lesson> lessons,
  required List<LmsEvent> lmsClasses,
  DateTime? semesterStart,
}) {
  final start = dayOnly(day);
  final end = DateTime(start.year, start.month, start.day + 1);
  final startMs = start.millisecondsSinceEpoch;
  final endMs = end.millisecondsSinceEpoch;
  final result = <ScheduleEntry>[
    for (final l in lessons)
      if (lessonOccursOn(l, start, semesterStart: semesterStart))
        ScheduleEntry.lesson(l),
    for (final e in lmsClasses)
      if (!e.isDeleted &&
          e.startsAt.toInt() >= startMs &&
          e.startsAt.toInt() < endMs)
        ScheduleEntry.lms(e),
  ];
  result.sort((a, b) {
    final c = a.startMinutes.compareTo(b.startMinutes);
    if (c != 0) return c;
    if (a.isLms == b.isLms) return 0;
    return a.isLms ? 1 : -1;
  });
  return result;
}

/// First and last calendar day on which the timetable has an entry.
///
/// [first] is null when the timetable has no known beginning (a repeating
/// lesson without `validFrom`) and [last] is null when it has no known end
/// (a repeating lesson without `validTo`); both are null when it is empty.
class ScheduleSpan {
  final DateTime? first;
  final DateTime? last;

  const ScheduleSpan({this.first, this.last});

  /// [day] lies after the last entry: the timetable is over by then.
  bool endedBefore(DateTime day) =>
      last != null && dayOnly(day).isAfter(last!);

  /// [day] lies before the first entry: the timetable has not begun yet.
  bool startsAfter(DateTime day) =>
      first != null && dayOnly(day).isBefore(first!);
}

/// Whether a timetable with a period of validity (the imported group
/// timetable) is in force on [day]: some repeating lesson has `validFrom` /
/// `validTo` around it. Lessons without any bound say nothing about periods.
bool timetableCovers(DateTime day, List<Lesson> lessons) {
  final key = dateKey(day);
  for (final l in lessons) {
    if (l.isDeleted || l.isCancelled) continue;
    final specific = l.specificDate;
    if (specific != null && specific.isNotEmpty) continue;
    final from = l.validFrom ?? '';
    final to = l.validTo ?? '';
    if (from.isEmpty && to.isEmpty) continue;
    if (from.isNotEmpty && key.compareTo(from) < 0) continue;
    if (to.isNotEmpty && key.compareTo(to) > 0) continue;
    return true;
  }
  return false;
}

DateTime? _parseDay(String? key) {
  if (key == null || key.isEmpty) return null;
  final d = DateTime.tryParse(key);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Nearest occurrence of the repeating [lesson] going from [from] in the
/// direction of [step] (+1 forward, -1 back). Week parity may skip a week,
/// so two weeks are tried.
DateTime? _occurrenceNear(
  Lesson lesson,
  DateTime from,
  int step, {
  DateTime? semesterStart,
}) {
  final shift = step > 0
      ? (lesson.dayOfWeek - from.weekday + 7) % 7
      : -((from.weekday - lesson.dayOfWeek + 7) % 7);
  for (var week = 0; week < 2; week++) {
    final d = DateTime(from.year, from.month, from.day + shift + 7 * week * step);
    if (lessonOccursOn(lesson, d, semesterStart: semesterStart)) return d;
  }
  return null;
}

/// See [ScheduleSpan]. Deleted and cancelled lessons are ignored.
ScheduleSpan scheduleSpan({
  required List<Lesson> lessons,
  required List<LmsEvent> lmsClasses,
  DateTime? semesterStart,
}) {
  DateTime? first;
  DateTime? last;
  var openStart = false;
  var openEnd = false;

  void add(DateTime d) {
    if (first == null || d.isBefore(first!)) first = d;
    if (last == null || d.isAfter(last!)) last = d;
  }

  for (final l in lessons) {
    if (l.isDeleted || l.isCancelled) continue;
    final specific = _parseDay(l.specificDate);
    if (specific != null) {
      add(specific);
      continue;
    }
    final from = _parseDay(l.validFrom);
    final to = _parseDay(l.validTo);
    if (from == null) {
      openStart = true;
    } else {
      final d = _occurrenceNear(l, from, 1, semesterStart: semesterStart);
      if (d != null) add(d);
    }
    if (to == null) {
      openEnd = true;
    } else {
      final d = _occurrenceNear(l, to, -1, semesterStart: semesterStart);
      if (d != null) add(d);
    }
  }
  for (final e in lmsClasses) {
    if (e.isDeleted) continue;
    add(dayOnly(DateTime.fromMillisecondsSinceEpoch(e.startsAt.toInt())));
  }
  return ScheduleSpan(
    first: openStart ? null : first,
    last: openEnd ? null : last,
  );
}
