import 'package:equatable/equatable.dart';

abstract class CollegeEvent extends Equatable {
  const CollegeEvent();
  @override
  List<Object?> get props => [];
}

/// Загрузить оценки/задания и расписание (сначала кэш, затем сервер).
class LoadCollegeDataEvent extends CollegeEvent {
  const LoadCollegeDataEvent();
}

/// Заново собрать данные на портале SmartNation (pull-to-refresh).
class RefreshCollegeDataEvent extends CollegeEvent {
  const RefreshCollegeDataEvent();
}

/// Сброс при выходе из аккаунта.
class ClearCollegeDataEvent extends CollegeEvent {
  const ClearCollegeDataEvent();
}
