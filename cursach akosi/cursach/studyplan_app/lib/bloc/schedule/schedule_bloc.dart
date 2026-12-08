import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/schedule_repository.dart';
import '../../data/services/schedule_exchange_service.dart';
import 'schedule_event.dart';
import 'schedule_state.dart';

class ScheduleBloc extends Bloc<ScheduleEvent, ScheduleState> {
  final ScheduleRepository _scheduleRepository;
  final AuthRepository _authRepository;
  final ScheduleExchangeService _exchangeService;

  ScheduleBloc({
    required ScheduleRepository scheduleRepository,
    required AuthRepository authRepository,
    ScheduleExchangeService? exchangeService,
  })  : _scheduleRepository = scheduleRepository,
        _authRepository = authRepository,
        _exchangeService = exchangeService ?? ScheduleExchangeService(),
        super(ScheduleState(
          selectedDay: DateTime.now().weekday, // Автовыбор текущего дня недели (1-7)
        )) {
    on<LoadScheduleEvent>(_onLoadSchedule);
    on<SelectDayEvent>(_onSelectDay);
    on<ChangeWeekEvent>(_onChangeWeek);
    on<CreateSubjectEvent>(_onCreateSubject);
    on<DeleteSubjectEvent>(_onDeleteSubject);
    on<CreateLessonEvent>(_onCreateLesson);
    on<ToggleCancelLessonEvent>(_onToggleCancelLesson);
    on<DeleteLessonEvent>(_onDeleteLesson);
    on<ImportScheduleEvent>(_onImportSchedule);
  }

  Future<void> _onLoadSchedule(LoadScheduleEvent event, Emitter<ScheduleState> emit) async {
    emit(state.copyWith(status: ScheduleStatus.loading));
    try {
      final subjects = await _scheduleRepository.getSubjects();
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(
        status: ScheduleStatus.loaded,
        subjects: subjects,
        lessons: lessons,
        selectedDay: event.selectedDay ?? state.selectedDay,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: ScheduleStatus.error,
        errorMessage: 'Ошибка загрузки расписания: $e',
      ));
    }
  }

  void _onSelectDay(SelectDayEvent event, Emitter<ScheduleState> emit) {
    emit(state.copyWith(selectedDay: event.dayOfWeek));
  }

  void _onChangeWeek(ChangeWeekEvent event, Emitter<ScheduleState> emit) {
    if (event.delta == 0) {
      emit(state.copyWith(weekOffset: 0, selectedDay: DateTime.now().weekday));
    } else {
      emit(state.copyWith(weekOffset: state.weekOffset + event.delta));
    }
  }

  Future<void> _onCreateSubject(CreateSubjectEvent event, Emitter<ScheduleState> emit) async {
    try {
      final user = await _authRepository.getCurrentUser();
      await _scheduleRepository.addSubject(
        userId: user.id,
        title: event.title,
        teacherName: event.teacherName,
        colorHex: event.colorHex,
      );
      final subjects = await _scheduleRepository.getSubjects();
      emit(state.copyWith(
        subjects: subjects,
        successMessage: 'Предмет "${event.title}" добавлен',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Не удалось добавить предмет: $e'));
    }
  }

  Future<void> _onDeleteSubject(DeleteSubjectEvent event, Emitter<ScheduleState> emit) async {
    try {
      await _scheduleRepository.deleteSubject(event.subjectId);
      final subjects = await _scheduleRepository.getSubjects();
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(
        subjects: subjects,
        lessons: lessons,
        successMessage: 'Предмет удален',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Не удалось удалить предмет: $e'));
    }
  }

  Future<void> _onCreateLesson(CreateLessonEvent event, Emitter<ScheduleState> emit) async {
    try {
      final user = await _authRepository.getCurrentUser();
      await _scheduleRepository.addLesson(
        userId: user.id,
        subjectId: event.subjectId,
        dayOfWeek: event.dayOfWeek,
        startTime: event.startTime,
        endTime: event.endTime,
        classroom: event.classroom,
        lessonType: event.lessonType,
        specificDate: event.specificDate,
        validFrom: event.validFrom,
        validTo: event.validTo,
      );
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(
        lessons: lessons,
        successMessage: 'Занятие добавлено в расписание',
      ));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Не удалось сохранить пару: $e'));
    }
  }

  Future<void> _onToggleCancelLesson(ToggleCancelLessonEvent event, Emitter<ScheduleState> emit) async {
    try {
      await _scheduleRepository.toggleLessonCancel(event.lessonId, event.isCancelled);
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(lessons: lessons));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Ошибка обновления статуса пары: $e'));
    }
  }

  Future<void> _onDeleteLesson(DeleteLessonEvent event, Emitter<ScheduleState> emit) async {
    try {
      await _scheduleRepository.deleteLesson(event.lessonId);
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(lessons: lessons, successMessage: 'Занятие удалено'));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Ошибка удаления пары: $e'));
    }
  }

  Future<void> _onImportSchedule(ImportScheduleEvent event, Emitter<ScheduleState> emit) async {
    emit(state.copyWith(status: ScheduleStatus.loading));
    try {
      final user = await _authRepository.getCurrentUser();
      final count = await _exchangeService.importScheduleFromJson(
        jsonString: event.jsonContent,
        currentUserId: user.id,
        validFrom: event.validFrom,
        validTo: event.validTo,
      );
      final subjects = await _scheduleRepository.getSubjects();
      final lessons = await _scheduleRepository.getLessons();
      emit(state.copyWith(
        status: ScheduleStatus.loaded,
        subjects: subjects,
        lessons: lessons,
        successMessage: 'Успешно импортировано занятий: $count',
      ));
    } catch (e) {
      emit(state.copyWith(
        status: ScheduleStatus.loaded,
        errorMessage: 'Ошибка импорта расписания: $e',
      ));
    }
  }
}
