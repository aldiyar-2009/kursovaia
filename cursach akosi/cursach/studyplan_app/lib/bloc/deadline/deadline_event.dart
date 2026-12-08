import 'package:equatable/equatable.dart';
import '../../data/models/attachment_model.dart';
import '../../data/models/deadline_model.dart';

abstract class DeadlineEvent extends Equatable {
  const DeadlineEvent();
  @override
  List<Object?> get props => [];
}

class LoadDeadlinesEvent extends DeadlineEvent {
  final String? statusFilter;
  final int? priorityFilter;

  const LoadDeadlinesEvent({
    this.statusFilter,
    this.priorityFilter,
  });

  @override
  List<Object?> get props => [statusFilter, priorityFilter];
}

class SetDeadlineCategoryFilterEvent extends DeadlineEvent {
  final String? categoryFilter; // null = все категории
  const SetDeadlineCategoryFilterEvent(this.categoryFilter);
  @override
  List<Object?> get props => [categoryFilter];
}

class SetDeadlineStatusFilterEvent extends DeadlineEvent {
  final String statusFilter; // 'all' | 'in_progress' | 'completed' | 'overdue'
  const SetDeadlineStatusFilterEvent(this.statusFilter);
  @override
  List<Object?> get props => [statusFilter];
}

class SetDeadlinePriorityFilterEvent extends DeadlineEvent {
  final int? priorityFilter; // null = all, 1, 2, 3
  const SetDeadlinePriorityFilterEvent(this.priorityFilter);
  @override
  List<Object?> get props => [priorityFilter];
}

class CreateDeadlineEvent extends DeadlineEvent {
  final String title;
  final String? description;
  final String? subjectId;
  final DateTime dueDate;
  final int priority;
  final String category;
  final int? sourceEventId; // добавлено из мероприятия
  final String? sourceHomeworkId; // добавлено из ДЗ группы
  final List<AttachmentModel> attachments;

  const CreateDeadlineEvent({
    required this.title,
    this.description,
    this.subjectId,
    required this.dueDate,
    this.priority = 2,
    this.category = DeadlineCategory.study,
    this.sourceEventId,
    this.sourceHomeworkId,
    this.attachments = const [],
  });

  @override
  List<Object?> get props => [
        title,
        description,
        subjectId,
        dueDate,
        priority,
        category,
        sourceEventId,
        sourceHomeworkId,
        attachments,
      ];
}

class ToggleDeadlineStatusEvent extends DeadlineEvent {
  final String deadlineId;
  final String newStatus; // 'in_progress' | 'completed' | 'failed'

  const ToggleDeadlineStatusEvent({
    required this.deadlineId,
    required this.newStatus,
  });

  @override
  List<Object?> get props => [deadlineId, newStatus];
}

class UpdateDeadlineEvent extends DeadlineEvent {
  final DeadlineModel deadline;
  const UpdateDeadlineEvent(this.deadline);
  @override
  List<Object?> get props => [deadline];
}

class DeleteDeadlineEvent extends DeadlineEvent {
  final String deadlineId;
  const DeleteDeadlineEvent(this.deadlineId);
  @override
  List<Object?> get props => [deadlineId];
}
