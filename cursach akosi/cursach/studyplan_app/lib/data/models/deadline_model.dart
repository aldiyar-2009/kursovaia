import 'package:equatable/equatable.dart';
import 'subject_model.dart';
import 'attachment_model.dart';

/// Категории дедлайнов: не только учёба, но и курсы, личные дела, проекты.
class DeadlineCategory {
  static const study = 'study';
  static const course = 'course';
  static const personal = 'personal';
  static const project = 'project';
  static const event = 'event';
  static const homework = 'homework';

  static const all = [study, course, personal, project, event, homework];

  static String label(String category) {
    switch (category) {
      case course:
        return 'Курсы';
      case personal:
        return 'Личное';
      case project:
        return 'Проект';
      case event:
        return 'Мероприятие';
      case homework:
        return 'ДЗ группы';
      case study:
      default:
        return 'Учёба';
    }
  }
}

class DeadlineModel extends Equatable {
  final String id;
  final String userId;
  final String? groupId;
  final String? subjectId;
  final String title;
  final String? description;
  final DateTime dueDate;
  final String status; // 'in_progress' | 'completed' | 'failed'
  final int priority; // 1 - Low, 2 - Medium, 3 - High
  final bool isGroup; // устарело: общие ДЗ теперь в группе, у копии есть sourceHomeworkId
  final String category;
  final int? sourceEventId; // добавлено из мероприятия
  final String? sourceHomeworkId; // добавлено из ДЗ группы
  final String syncStatus;
  final bool isDeleted;
  final DateTime updatedAt;

  // Опциональные зависимости для UI
  final SubjectModel? subject;
  final List<AttachmentModel> attachments;

  const DeadlineModel({
    required this.id,
    required this.userId,
    this.groupId,
    this.subjectId,
    required this.title,
    this.description,
    required this.dueDate,
    this.status = 'in_progress',
    this.priority = 2,
    this.isGroup = false,
    this.category = DeadlineCategory.study,
    this.sourceEventId,
    this.sourceHomeworkId,
    this.syncStatus = 'pending_create',
    this.isDeleted = false,
    required this.updatedAt,
    this.subject,
    this.attachments = const [],
  });

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isOverdue => status == 'in_progress' && dueDate.isBefore(DateTime.now());

  DeadlineModel copyWith({
    String? id,
    String? userId,
    String? groupId,
    String? subjectId,
    String? title,
    String? description,
    DateTime? dueDate,
    String? status,
    int? priority,
    bool? isGroup,
    String? category,
    int? sourceEventId,
    String? sourceHomeworkId,
    String? syncStatus,
    bool? isDeleted,
    DateTime? updatedAt,
    SubjectModel? subject,
    List<AttachmentModel>? attachments,
  }) {
    return DeadlineModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      groupId: groupId ?? this.groupId,
      subjectId: subjectId ?? this.subjectId,
      title: title ?? this.title,
      description: description ?? this.description,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      isGroup: isGroup ?? this.isGroup,
      category: category ?? this.category,
      sourceEventId: sourceEventId ?? this.sourceEventId,
      sourceHomeworkId: sourceHomeworkId ?? this.sourceHomeworkId,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
      subject: subject ?? this.subject,
      attachments: attachments ?? this.attachments,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'group_id': groupId,
      'subject_id': subjectId,
      'title': title,
      'description': description,
      'due_date': dueDate.toUtc().toIso8601String(),
      'status': status,
      'priority': priority,
      'is_group': isGroup ? 1 : 0,
      'category': category,
      'source_event_id': sourceEventId,
      'source_homework_id': sourceHomeworkId,
      'sync_status': syncStatus,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory DeadlineModel.fromMap(
    Map<String, dynamic> map, {
    SubjectModel? subject,
    List<AttachmentModel> attachments = const [],
  }) {
    return DeadlineModel(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      groupId: map['group_id'] as String?,
      subjectId: map['subject_id'] as String?,
      title: map['title'] as String,
      description: map['description'] as String?,
      dueDate: DateTime.parse(map['due_date'] as String),
      status: (map['status'] as String?) ?? 'in_progress',
      priority: (map['priority'] as int?) ?? 2,
      isGroup: (map['is_group'] as int?) == 1,
      category: (map['category'] as String?) ?? DeadlineCategory.study,
      sourceEventId: map['source_event_id'] as int?,
      sourceHomeworkId: map['source_homework_id'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'synced',
      isDeleted: (map['is_deleted'] as int?) == 1,
      updatedAt: DateTime.parse(map['updated_at'] as String),
      subject: subject,
      attachments: attachments,
    );
  }

  Map<String, dynamic> toSyncJson() {
    return {
      'id': id,
      'subject_id': subjectId,
      'title': title,
      'description': description,
      'due_date': dueDate.toUtc().toIso8601String(),
      'status': status,
      'priority': priority,
      'category': category,
      'source_event_id': sourceEventId,
      'source_homework_id': sourceHomeworkId,
      'is_deleted': isDeleted,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory DeadlineModel.fromSyncJson(
    Map<String, dynamic> json, {
    String? defaultUserId,
    SubjectModel? subject,
  }) {
    return DeadlineModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? defaultUserId ?? '',
      groupId: json['group_id'] as String?,
      subjectId: json['subject_id'] as String?,
      title: json['title'] as String,
      description: json['description'] as String?,
      dueDate: DateTime.parse(json['due_date'] as String),
      status: (json['status'] as String?) ?? 'in_progress',
      priority: (json['priority'] as num?)?.toInt() ?? 2,
      category: (json['category'] as String?) ?? DeadlineCategory.study,
      sourceEventId: (json['source_event_id'] as num?)?.toInt(),
      sourceHomeworkId: json['source_homework_id'] as String?,
      syncStatus: 'synced',
      isDeleted: json['is_deleted'] == true || json['is_deleted'] == 1,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      subject: subject,
    );
  }

  @override
  List<Object?> get props => [
        id,
        userId,
        groupId,
        subjectId,
        title,
        description,
        dueDate,
        status,
        priority,
        isGroup,
        category,
        sourceEventId,
        sourceHomeworkId,
        syncStatus,
        isDeleted,
        updatedAt,
      ];
}
