import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/college_repository.dart';
import 'college_event.dart';
import 'college_state.dart';

/// Оценки, статистика, задания SmartNation и расписание группы.
class CollegeBloc extends Bloc<CollegeEvent, CollegeState> {
  final CollegeRepository _repository;

  CollegeBloc({required CollegeRepository repository})
      : _repository = repository,
        super(const CollegeState()) {
    on<LoadCollegeDataEvent>(_onLoad);
    on<RefreshCollegeDataEvent>(_onRefresh);
    on<ClearCollegeDataEvent>((_, emit) => emit(const CollegeState()));
  }

  Future<void> _onLoad(LoadCollegeDataEvent event, Emitter<CollegeState> emit) async {
    // 1. Мгновенно показываем сохранённое.
    final cachedSnapshot = await _repository.cachedSnapshot();
    final cachedTimetable = await _repository.cachedTimetable();
    emit(state.copyWith(
      status: cachedSnapshot != null || cachedTimetable.isNotEmpty ? CollegeStatus.loaded : CollegeStatus.loading,
      snapshot: cachedSnapshot,
      timetable: cachedTimetable,
      refreshing: true,
    ));
    // 2. Обновляем с сервера.
    await _fetch(emit, refresh: false);
  }

  Future<void> _onRefresh(RefreshCollegeDataEvent event, Emitter<CollegeState> emit) async {
    emit(state.copyWith(refreshing: true));
    await _fetch(emit, refresh: true);
  }

  Future<void> _fetch(Emitter<CollegeState> emit, {required bool refresh}) async {
    String? error;
    var fromCache = false;
    var timetable = state.timetable;
    var snapshot = state.snapshot;

    try {
      final t = await _repository.getTimetable();
      timetable = t.data;
      fromCache |= t.fromCache;
    } on ApiException catch (e) {
      error = e.message;
    }
    try {
      final s = await _repository.getSnapshot(refresh: refresh);
      snapshot = s.data;
      fromCache |= s.fromCache;
    } on ApiException catch (e) {
      error = e.isNetworkError ? 'Нет соединения с сервером' : e.message;
    }

    emit(state.copyWith(
      status: snapshot == null && timetable.isEmpty && error != null ? CollegeStatus.error : CollegeStatus.loaded,
      snapshot: snapshot,
      timetable: timetable,
      refreshing: false,
      fromCache: fromCache,
      errorMessage: error,
    ));
  }
}
