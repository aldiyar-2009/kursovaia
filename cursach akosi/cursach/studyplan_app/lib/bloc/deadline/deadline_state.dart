import 'package:equatable/equatable.dart';
import '../../data/models/deadline_model.dart';

enum DeadlineStatus { initial, loading, loaded, error }

class DeadlineState extends Equatable {
  final DeadlineStatus status;
  final List<DeadlineModel> deadlines;
  final String statusFilter; // 'all' | 'in_progress' | 'completed' | 'overdue'
  final int? priorityFilter; // null = all, 1, 2, 3
  final String? categoryFilter; // null = все категории
  final Set<int> addedEventIds; // мероприятия, уже добавленные в план
  final Set<String> addedHomeworkIds; // ДЗ группы, уже добавленные в дедлайны
  final String? errorMessage;
  final String? successMessage;

  const DeadlineState({
    this.status = DeadlineStatus.initial,
    this.deadlines = const [],
    this.statusFilter = 'all',
    this.priorityFilter,
    this.categoryFilter,
    this.addedEventIds = const {},
    this.addedHomeworkIds = const {},
    this.errorMessage,
    this.successMessage,
  });

  // Быстрые счетчики для панели фильтров
  int get totalCount => deadlines.length;
  int get inProgressCount => deadlines.where((d) => d.status == 'in_progress' && !d.isOverdue).length;
  int get completedCount => deadlines.where((d) => d.status == 'completed').length;
  int get overdueCount => deadlines.where((d) => d.isOverdue).length;

  DeadlineState copyWith({
    DeadlineStatus? status,
    List<DeadlineModel>? deadlines,
    String? statusFilter,
    int? priorityFilter,
    bool clearPriorityFilter = false,
    String? categoryFilter,
    bool clearCategoryFilter = false,
    Set<int>? addedEventIds,
    Set<String>? addedHomeworkIds,
    String? errorMessage,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) {
    return DeadlineState(
      status: status ?? this.status,
      deadlines: deadlines ?? this.deadlines,
      statusFilter: statusFilter ?? this.statusFilter,
      priorityFilter: clearPriorityFilter ? null : (priorityFilter ?? this.priorityFilter),
      categoryFilter: clearCategoryFilter ? null : (categoryFilter ?? this.categoryFilter),
      addedEventIds: addedEventIds ?? this.addedEventIds,
      addedHomeworkIds: addedHomeworkIds ?? this.addedHomeworkIds,
      // Сообщения одноразовые: без явной передачи сбрасываются.
      errorMessage: clearError ? null : errorMessage,
      successMessage: clearSuccess ? null : successMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        deadlines,
        statusFilter,
        priorityFilter,
        categoryFilter,
        addedEventIds,
        addedHomeworkIds,
        errorMessage,
        successMessage,
      ];
}
