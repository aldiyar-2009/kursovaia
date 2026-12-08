import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/deadline_repository.dart';
import 'deadline_event.dart';
import 'deadline_state.dart';

class DeadlineBloc extends Bloc<DeadlineEvent, DeadlineState> {
  final DeadlineRepository _deadlineRepository;
  final AuthRepository _authRepository;

  DeadlineBloc({
    required DeadlineRepository deadlineRepository,
    required AuthRepository authRepository,
  })  : _deadlineRepository = deadlineRepository,
        _authRepository = authRepository,
        super(const DeadlineState()) {
    on<LoadDeadlinesEvent>(_onLoadDeadlines);
    on<SetDeadlineStatusFilterEvent>(_onSetStatusFilter);
    on<SetDeadlinePriorityFilterEvent>(_onSetPriorityFilter);
    on<SetDeadlineCategoryFilterEvent>(_onSetCategoryFilter);
    on<CreateDeadlineEvent>(_onCreateDeadline);
    on<ToggleDeadlineStatusEvent>(_onToggleDeadlineStatus);
    on<UpdateDeadlineEvent>(_onUpdateDeadline);
    on<DeleteDeadlineEvent>(_onDeleteDeadline);
  }

  Future<void> _onLoadDeadlines(LoadDeadlinesEvent event, Emitter<DeadlineState> emit) async {
    emit(state.copyWith(status: DeadlineStatus.loading));
    try {
      final filter = event.statusFilter ?? state.statusFilter;
      final priority = event.priorityFilter;
      final deadlines = await _deadlineRepository.getDeadlines(
        statusFilter: filter,
        priorityFilter: priority,
        categoryFilter: state.categoryFilter,
      );
      final added = await _deadlineRepository.addedSources();
      emit(state.copyWith(
        status: DeadlineStatus.loaded,
        deadlines: deadlines,
        statusFilter: filter,
        priorityFilter: priority,
        clearPriorityFilter: priority == null,
        addedEventIds: added.events,
        addedHomeworkIds: added.homework,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: DeadlineStatus.error,
        errorMessage: 'Ошибка загрузки дедлайнов: $e',
      ));
    }
  }

  void _onSetStatusFilter(SetDeadlineStatusFilterEvent event, Emitter<DeadlineState> emit) {
    add(LoadDeadlinesEvent(
      statusFilter: event.statusFilter,
      priorityFilter: state.priorityFilter,
    ));
  }

  void _onSetPriorityFilter(SetDeadlinePriorityFilterEvent event, Emitter<DeadlineState> emit) {
    add(LoadDeadlinesEvent(
      statusFilter: state.statusFilter,
      priorityFilter: event.priorityFilter,
    ));
  }

  void _onSetCategoryFilter(SetDeadlineCategoryFilterEvent event, Emitter<DeadlineState> emit) {
    emit(state.copyWith(
      categoryFilter: event.categoryFilter,
      clearCategoryFilter: event.categoryFilter == null,
    ));
    add(_reload());
  }

  /// Перезагрузка с текущими фильтрами.
  LoadDeadlinesEvent _reload() =>
      LoadDeadlinesEvent(statusFilter: state.statusFilter, priorityFilter: state.priorityFilter);

  Future<void> _onCreateDeadline(CreateDeadlineEvent event, Emitter<DeadlineState> emit) async {
    try {
      // ДЗ группы и мероприятия не добавляем дважды.
      if ((event.sourceEventId != null || event.sourceHomeworkId != null) &&
          await _deadlineRepository.existsFromSource(
            eventId: event.sourceEventId,
            homeworkId: event.sourceHomeworkId,
          )) {
        emit(state.copyWith(successMessage: 'Уже есть в ваших дедлайнах'));
        return;
      }
      final user = await _authRepository.getCurrentUser();
      await _deadlineRepository.addDeadline(
        userId: user.id,
        subjectId: event.subjectId,
        title: event.title,
        description: event.description,
        dueDate: event.dueDate,
        priority: event.priority,
        category: event.category,
        sourceEventId: event.sourceEventId,
        sourceHomeworkId: event.sourceHomeworkId,
        attachments: event.attachments,
      );
      add(_reload());
      emit(state.copyWith(
        successMessage:
            event.sourceEventId != null ? 'Мероприятие добавлено в ваш план' : 'Дедлайн добавлен в список',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Не удалось сохранить дедлайн: $e'));
    }
  }

  Future<void> _onToggleDeadlineStatus(ToggleDeadlineStatusEvent event, Emitter<DeadlineState> emit) async {
    try {
      await _deadlineRepository.toggleStatus(event.deadlineId, event.newStatus);
      add(_reload());
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Ошибка смены статуса: $e'));
    }
  }

  Future<void> _onUpdateDeadline(UpdateDeadlineEvent event, Emitter<DeadlineState> emit) async {
    try {
      await _deadlineRepository.updateDeadline(event.deadline);
      add(_reload());
      emit(state.copyWith(successMessage: 'Дедлайн обновлен'));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Ошибка сохранения: $e'));
    }
  }

  Future<void> _onDeleteDeadline(DeleteDeadlineEvent event, Emitter<DeadlineState> emit) async {
    try {
      await _deadlineRepository.deleteDeadline(event.deadlineId);
      add(_reload());
      emit(state.copyWith(successMessage: 'Дедлайн удален'));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Ошибка удаления дедлайна: $e'));
    }
  }
}
