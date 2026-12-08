import 'package:equatable/equatable.dart';
import '../../data/models/lesson_model.dart';
import '../../data/models/subject_model.dart';

enum ScheduleStatus { initial, loading, loaded, error }

class ScheduleState extends Equatable {
  final ScheduleStatus status;
  final int selectedDay; // 1 (Пн) - 7 (Вс)
  final int weekOffset; // 0 — текущая неделя, -1 — прошлая, 1 — следующая
  final List<LessonModel> lessons;
  final List<SubjectModel> subjects;
  final String? errorMessage;
  final String? successMessage;

  const ScheduleState({
    this.status = ScheduleStatus.initial,
    this.selectedDay = 1,
    this.weekOffset = 0,
    this.lessons = const [],
    this.subjects = const [],
    this.errorMessage,
    this.successMessage,
  });

  /// Понедельник выбранной недели.
  DateTime get weekStart {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return today.subtract(Duration(days: today.weekday - 1)).add(Duration(days: 7 * weekOffset));
  }

  /// Дата выбранного дня.
  DateTime get selectedDate => weekStart.add(Duration(days: selectedDay - 1));

  /// Личные пары на выбранную дату (с учётом периода действия и разовых переносов).
  List<LessonModel> get lessonsForSelectedDay {
    final d = selectedDate;
    final ymd = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return lessons.where((l) {
      if (l.specificDate != null) return l.specificDate == ymd;
      if (l.dayOfWeek != selectedDay) return false;
      return l.validFrom.compareTo(ymd) <= 0 && (l.validTo == null || l.validTo!.compareTo(ymd) >= 0);
    }).toList();
  }

  ScheduleState copyWith({
    ScheduleStatus? status,
    int? selectedDay,
    int? weekOffset,
    List<LessonModel>? lessons,
    List<SubjectModel>? subjects,
    String? errorMessage,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) {
    return ScheduleState(
      status: status ?? this.status,
      selectedDay: selectedDay ?? this.selectedDay,
      weekOffset: weekOffset ?? this.weekOffset,
      lessons: lessons ?? this.lessons,
      subjects: subjects ?? this.subjects,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess ? null : (successMessage ?? this.successMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        selectedDay,
        weekOffset,
        lessons,
        subjects,
        errorMessage,
        successMessage,
      ];
}
