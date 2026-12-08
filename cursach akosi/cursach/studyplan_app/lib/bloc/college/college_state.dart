import 'package:equatable/equatable.dart';
import '../../data/models/college_models.dart';

enum CollegeStatus { initial, loading, loaded, error }

class CollegeState extends Equatable {
  final CollegeStatus status;
  final SnSnapshot? snapshot;
  final List<CollegeLesson> timetable;
  final bool refreshing;
  final bool fromCache; // нет сети — показаны сохранённые данные
  final String? errorMessage;

  const CollegeState({
    this.status = CollegeStatus.initial,
    this.snapshot,
    this.timetable = const [],
    this.refreshing = false,
    this.fromCache = false,
    this.errorMessage,
  });

  /// Пары колледжа в конкретный день (с учётом периода действия расписания).
  List<CollegeLesson> lessonsOn(DateTime date) =>
      timetable.where((l) => l.occursOn(date)).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));

  CollegeState copyWith({
    CollegeStatus? status,
    SnSnapshot? snapshot,
    List<CollegeLesson>? timetable,
    bool? refreshing,
    bool? fromCache,
    String? errorMessage,
  }) {
    return CollegeState(
      status: status ?? this.status,
      snapshot: snapshot ?? this.snapshot,
      timetable: timetable ?? this.timetable,
      refreshing: refreshing ?? this.refreshing,
      fromCache: fromCache ?? this.fromCache,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, snapshot, timetable, refreshing, fromCache, errorMessage];
}
