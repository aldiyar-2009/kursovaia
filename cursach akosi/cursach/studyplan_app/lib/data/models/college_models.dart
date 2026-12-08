import 'package:equatable/equatable.dart';

/// Модели данных колледжа: оценки и задания из SmartNation, расписание группы.

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());

class SnGrade extends Equatable {
  final String? date; // YYYY-MM-DD
  final double? value;
  final String label; // "90", "Н"
  final bool absent;
  final bool failed;
  final String? theme;
  final bool isExam;

  const SnGrade({
    this.date,
    this.value,
    required this.label,
    this.absent = false,
    this.failed = false,
    this.theme,
    this.isExam = false,
  });

  factory SnGrade.fromJson(Map<String, dynamic> j) => SnGrade(
        date: j['date'] as String?,
        value: (j['value'] as num?)?.toDouble(),
        label: (j['label'] ?? '').toString(),
        absent: j['absent'] == true,
        failed: j['failed'] == true,
        theme: j['theme'] as String?,
        isExam: j['is_exam'] == true,
      );

  @override
  List<Object?> get props => [date, value, label, absent, failed, theme, isExam];
}

class SnSubject extends Equatable {
  final String id;
  final String name;
  final String? kind; // «Теоретическое обучение» / «Производственное обучение»
  final String? teacher;
  final List<SnGrade> grades;
  final double? average;
  final int absences;

  const SnSubject({
    required this.id,
    required this.name,
    this.kind,
    this.teacher,
    this.grades = const [],
    this.average,
    this.absences = 0,
  });

  factory SnSubject.fromJson(Map<String, dynamic> j) => SnSubject(
        id: j['id'].toString(),
        name: (j['name'] ?? '').toString(),
        kind: j['kind'] as String?,
        teacher: j['teacher'] as String?,
        grades: ((j['grades'] as List?) ?? []).map((g) => SnGrade.fromJson(g as Map<String, dynamic>)).toList(),
        average: (j['average'] as num?)?.toDouble(),
        absences: (j['absences'] as num?)?.toInt() ?? 0,
      );

  @override
  List<Object?> get props => [id, name, kind, teacher, grades, average, absences];
}

class SnAssignment extends Equatable {
  final String id;
  final String title;
  final String subject;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final String? status; // «В ожидании», «На проверке», «Проверено»
  final num? result;
  final String? url;
  final bool closed;
  final bool isCurrent;

  const SnAssignment({
    required this.id,
    required this.title,
    required this.subject,
    this.createdAt,
    this.expiresAt,
    this.status,
    this.result,
    this.url,
    this.closed = false,
    this.isCurrent = false,
  });

  factory SnAssignment.fromJson(Map<String, dynamic> j) => SnAssignment(
        id: j['id'].toString(),
        title: (j['title'] ?? '').toString(),
        subject: (j['subject'] ?? '').toString(),
        createdAt: _date(j['created_at']),
        expiresAt: _date(j['expires_at']),
        status: j['status'] as String?,
        result: j['result'] as num?,
        url: j['url'] as String?,
        closed: j['closed'] == true,
        isCurrent: j['is_current'] == true,
      );

  @override
  List<Object?> get props => [id, title, subject, expiresAt, status, result, closed, isCurrent];
}

class SnStats extends Equatable {
  final double? gpa;
  final int gradesCount;
  final int excellentCount;
  final int retakesCount;
  final int absences;
  final List<String> subjectsAtRisk;

  const SnStats({
    this.gpa,
    this.gradesCount = 0,
    this.excellentCount = 0,
    this.retakesCount = 0,
    this.absences = 0,
    this.subjectsAtRisk = const [],
  });

  factory SnStats.fromJson(Map<String, dynamic> j) => SnStats(
        gpa: (j['gpa'] as num?)?.toDouble(),
        gradesCount: (j['grades_count'] as num?)?.toInt() ?? 0,
        excellentCount: (j['excellent_count'] as num?)?.toInt() ?? 0,
        retakesCount: (j['retakes_count'] as num?)?.toInt() ?? 0,
        absences: (j['absences'] as num?)?.toInt() ?? 0,
        subjectsAtRisk: ((j['subjects_at_risk'] as List?) ?? []).map((e) => e.toString()).toList(),
      );

  @override
  List<Object?> get props => [gpa, gradesCount, excellentCount, retakesCount, absences, subjectsAtRisk];
}

/// Снимок данных SmartNation (GET /api/smartnation/snapshot).
class SnSnapshot extends Equatable {
  final String? group;
  final int? course;
  final String? qualification;
  final String? curator;
  final List<SnSubject> subjects;
  final SnStats stats;
  final List<SnAssignment> assignments;
  final DateTime? syncedAt;

  const SnSnapshot({
    this.group,
    this.course,
    this.qualification,
    this.curator,
    this.subjects = const [],
    this.stats = const SnStats(),
    this.assignments = const [],
    this.syncedAt,
  });

  List<SnAssignment> get currentAssignments => assignments.where((a) => a.isCurrent).toList()
    ..sort((a, b) => (a.expiresAt ?? DateTime(2100)).compareTo(b.expiresAt ?? DateTime(2100)));

  List<SnAssignment> get pastAssignments => assignments.where((a) => !a.isCurrent).toList();

  factory SnSnapshot.fromJson(Map<String, dynamic> j) {
    final profile = (j['profile'] as Map<String, dynamic>?) ?? {};
    return SnSnapshot(
      group: profile['group'] as String?,
      course: (profile['course'] as num?)?.toInt(),
      qualification: profile['qualification'] as String?,
      curator: profile['curator'] as String?,
      subjects: ((j['subjects'] as List?) ?? []).map((s) => SnSubject.fromJson(s as Map<String, dynamic>)).toList(),
      stats: SnStats.fromJson((j['stats'] as Map<String, dynamic>?) ?? {}),
      assignments:
          ((j['assignments'] as List?) ?? []).map((a) => SnAssignment.fromJson(a as Map<String, dynamic>)).toList(),
      syncedAt: _date(j['synced_at']),
    );
  }

  @override
  List<Object?> get props => [group, course, subjects, stats, assignments, syncedAt];
}

/// Пара из расписания колледжа (GET /api/timetable). Действует с validFrom по validTo.
class CollegeLesson extends Equatable {
  final int dayOfWeek;
  final int pairNo;
  final String startTime;
  final String endTime;
  final String subject;
  final String? teacher;
  final String? room;
  final String validFrom; // YYYY-MM-DD
  final String? validTo;
  final String? source;

  const CollegeLesson({
    required this.dayOfWeek,
    required this.pairNo,
    required this.startTime,
    required this.endTime,
    required this.subject,
    this.teacher,
    this.room,
    required this.validFrom,
    this.validTo,
    this.source,
  });

  factory CollegeLesson.fromJson(Map<String, dynamic> j) => CollegeLesson(
        dayOfWeek: (j['day_of_week'] as num).toInt(),
        pairNo: (j['pair_no'] as num).toInt(),
        startTime: j['start_time'] as String,
        endTime: j['end_time'] as String,
        subject: j['subject'] as String,
        teacher: j['teacher'] as String?,
        room: j['room'] as String?,
        validFrom: j['valid_from'] as String,
        validTo: j['valid_to'] as String?,
        source: j['source'] as String?,
      );

  /// Идёт ли эта пара в указанную дату.
  bool occursOn(DateTime date) {
    if (date.weekday != dayOfWeek) return false;
    final d = _ymd(date);
    return d.compareTo(validFrom) >= 0 && (validTo == null || d.compareTo(validTo!) <= 0);
  }

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  List<Object?> get props => [dayOfWeek, pairNo, startTime, subject, validFrom, validTo];
}
