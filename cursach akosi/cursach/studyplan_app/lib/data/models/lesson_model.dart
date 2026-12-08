import 'package:equatable/equatable.dart';
import 'subject_model.dart';

class LessonModel extends Equatable {
  final String id;
  final String subjectId;
  final String userId;
  final int dayOfWeek; // 1 (Пн) - 7 (Вс)
  final String startTime; // "HH:mm"
  final String endTime; // "HH:mm"
  final String? classroom;
  final String lessonType; // 'lecture' | 'practice' | 'lab'
  final bool isCancelled;
  final String? specificDate; // YYYY-MM-DD
  final String validFrom; // YYYY-MM-DD
  final String? validTo; // YYYY-MM-DD
  final String syncStatus;
  final bool isDeleted;
  final DateTime updatedAt;

  // Опционально подгружаемый связанный предмет для UI
  final SubjectModel? subject;

  const LessonModel({
    required this.id,
    required this.subjectId,
    required this.userId,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.classroom,
    this.lessonType = 'lecture',
    this.isCancelled = false,
    this.specificDate,
    required this.validFrom,
    this.validTo,
    this.syncStatus = 'pending_create',
    this.isDeleted = false,
    required this.updatedAt,
    this.subject,
  });

  String get lessonTypeRussian {
    switch (lessonType) {
      case 'practice':
        return 'Практика';
      case 'lab':
        return 'Лабораторная';
      case 'lecture':
      default:
        return 'Лекция';
    }
  }

  LessonModel copyWith({
    String? id,
    String? subjectId,
    String? userId,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    String? classroom,
    String? lessonType,
    bool? isCancelled,
    String? specificDate,
    String? validFrom,
    String? validTo,
    String? syncStatus,
    bool? isDeleted,
    DateTime? updatedAt,
    SubjectModel? subject,
  }) {
    return LessonModel(
      id: id ?? this.id,
      subjectId: subjectId ?? this.subjectId,
      userId: userId ?? this.userId,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      classroom: classroom ?? this.classroom,
      lessonType: lessonType ?? this.lessonType,
      isCancelled: isCancelled ?? this.isCancelled,
      specificDate: specificDate ?? this.specificDate,
      validFrom: validFrom ?? this.validFrom,
      validTo: validTo ?? this.validTo,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
      subject: subject ?? this.subject,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'subject_id': subjectId,
      'user_id': userId,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
      'classroom': classroom,
      'lesson_type': lessonType,
      'is_cancelled': isCancelled ? 1 : 0,
      'specific_date': specificDate,
      'valid_from': validFrom,
      'valid_to': validTo,
      'sync_status': syncStatus,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory LessonModel.fromMap(Map<String, dynamic> map, {SubjectModel? subject}) {
    return LessonModel(
      id: map['id'] as String,
      subjectId: map['subject_id'] as String,
      userId: map['user_id'] as String,
      dayOfWeek: map['day_of_week'] as int,
      startTime: map['start_time'] as String,
      endTime: map['end_time'] as String,
      classroom: map['classroom'] as String?,
      lessonType: (map['lesson_type'] as String?) ?? 'lecture',
      isCancelled: (map['is_cancelled'] as int?) == 1,
      specificDate: map['specific_date'] as String?,
      validFrom: map['valid_from'] as String,
      validTo: map['valid_to'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'synced',
      isDeleted: (map['is_deleted'] as int?) == 1,
      updatedAt: DateTime.parse(map['updated_at'] as String),
      subject: subject,
    );
  }

  Map<String, dynamic> toSyncJson() {
    return {
      'id': id,
      'subject_id': subjectId,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
      'classroom': classroom,
      'lesson_type': lessonType,
      'is_cancelled': isCancelled,
      'specific_date': specificDate,
      'valid_from': validFrom,
      'valid_to': validTo,
      'is_deleted': isDeleted,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory LessonModel.fromSyncJson(Map<String, dynamic> json, {String? defaultUserId}) {
    return LessonModel(
      id: json['id'] as String,
      subjectId: json['subject_id'] as String,
      userId: (json['user_id'] as String?) ?? defaultUserId ?? '',
      dayOfWeek: (json['day_of_week'] as num).toInt(),
      startTime: json['start_time'] as String,
      endTime: json['end_time'] as String,
      classroom: json['classroom'] as String?,
      lessonType: (json['lesson_type'] as String?) ?? 'lecture',
      isCancelled: json['is_cancelled'] == true || json['is_cancelled'] == 1,
      specificDate: json['specific_date']?.toString().split('T').first,
      validFrom: json['valid_from'] != null ? json['valid_from'].toString().split('T').first : '2026-09-01',
      validTo: json['valid_to']?.toString().split('T').first,
      syncStatus: 'synced',
      isDeleted: json['is_deleted'] == true || json['is_deleted'] == 1,
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  @override
  List<Object?> get props => [
        id,
        subjectId,
        userId,
        dayOfWeek,
        startTime,
        endTime,
        classroom,
        lessonType,
        isCancelled,
        specificDate,
        validFrom,
        validTo,
        syncStatus,
        isDeleted,
        updatedAt,
      ];
}
