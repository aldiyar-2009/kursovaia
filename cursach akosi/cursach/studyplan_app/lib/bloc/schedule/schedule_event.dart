import 'package:equatable/equatable.dart';

abstract class ScheduleEvent extends Equatable {
  const ScheduleEvent();
  @override
  List<Object?> get props => [];
}

class LoadScheduleEvent extends ScheduleEvent {
  final int? selectedDay;
  const LoadScheduleEvent({this.selectedDay});
  @override
  List<Object?> get props => [selectedDay];
}

class SelectDayEvent extends ScheduleEvent {
  final int dayOfWeek; // 1..7
  const SelectDayEvent(this.dayOfWeek);
  @override
  List<Object?> get props => [dayOfWeek];
}

/// Перейти на соседнюю неделю (delta = -1 / +1) или вернуться к текущей (delta = 0).
class ChangeWeekEvent extends ScheduleEvent {
  final int delta;
  const ChangeWeekEvent(this.delta);
  @override
  List<Object?> get props => [delta];
}

class CreateSubjectEvent extends ScheduleEvent {
  final String title;
  final String? teacherName;
  final String colorHex;

  const CreateSubjectEvent({
    required this.title,
    this.teacherName,
    this.colorHex = '#0F766E',
  });

  @override
  List<Object?> get props => [title, teacherName, colorHex];
}

class DeleteSubjectEvent extends ScheduleEvent {
  final String subjectId;
  const DeleteSubjectEvent(this.subjectId);
  @override
  List<Object?> get props => [subjectId];
}

class CreateLessonEvent extends ScheduleEvent {
  final String subjectId;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final String? classroom;
  final String lessonType;
  final String? specificDate;
  final String validFrom;
  final String? validTo;

  const CreateLessonEvent({
    required this.subjectId,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.classroom,
    this.lessonType = 'lecture',
    this.specificDate,
    required this.validFrom,
    this.validTo,
  });

  @override
  List<Object?> get props => [
        subjectId,
        dayOfWeek,
        startTime,
        endTime,
        classroom,
        lessonType,
        specificDate,
        validFrom,
        validTo,
      ];
}

class ToggleCancelLessonEvent extends ScheduleEvent {
  final String lessonId;
  final bool isCancelled;

  const ToggleCancelLessonEvent({
    required this.lessonId,
    required this.isCancelled,
  });

  @override
  List<Object?> get props => [lessonId, isCancelled];
}

class DeleteLessonEvent extends ScheduleEvent {
  final String lessonId;
  const DeleteLessonEvent(this.lessonId);
  @override
  List<Object?> get props => [lessonId];
}

class ImportScheduleEvent extends ScheduleEvent {
  final String jsonContent;
  final String? validFrom;
  final String? validTo;

  const ImportScheduleEvent({
    required this.jsonContent,
    this.validFrom,
    this.validTo,
  });

  @override
  List<Object?> get props => [jsonContent, validFrom, validTo];
}
