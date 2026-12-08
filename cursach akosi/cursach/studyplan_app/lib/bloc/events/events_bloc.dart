import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_client.dart';
import '../../data/models/event_model.dart';
import '../../data/repositories/events_repository.dart';

// ---------------------------------------------------------------- События

abstract class EventsEvent extends Equatable {
  const EventsEvent();
  @override
  List<Object?> get props => [];
}

class LoadEventsEvent extends EventsEvent {
  const LoadEventsEvent();
}

// ---------------------------------------------------------------- Состояние

enum EventsStatus { initial, loading, loaded, error }

class EventsState extends Equatable {
  final EventsStatus status;
  final List<EventModel> upcoming; // «Скоро»
  final List<EventModel> past; // «Прошедшие»
  final bool fromCache;
  final String? errorMessage;

  const EventsState({
    this.status = EventsStatus.initial,
    this.upcoming = const [],
    this.past = const [],
    this.fromCache = false,
    this.errorMessage,
  });

  EventsState copyWith({
    EventsStatus? status,
    List<EventModel>? upcoming,
    List<EventModel>? past,
    bool? fromCache,
    String? errorMessage,
  }) {
    return EventsState(
      status: status ?? this.status,
      upcoming: upcoming ?? this.upcoming,
      past: past ?? this.past,
      fromCache: fromCache ?? this.fromCache,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [status, upcoming, past, fromCache, errorMessage];
}

// ---------------------------------------------------------------- Bloc

/// Мероприятия университета (DSVR News и др.), разделённые на будущие и прошедшие.
class EventsBloc extends Bloc<EventsEvent, EventsState> {
  final EventsRepository _repository;

  EventsBloc({required EventsRepository repository})
      : _repository = repository,
        super(const EventsState()) {
    on<LoadEventsEvent>(_onLoad);
  }

  Future<void> _onLoad(LoadEventsEvent event, Emitter<EventsState> emit) async {
    if (state.status == EventsStatus.initial) emit(state.copyWith(status: EventsStatus.loading));
    try {
      final upcoming = await _repository.getEvents('upcoming');
      final past = await _repository.getEvents('past');
      emit(state.copyWith(
        status: EventsStatus.loaded,
        upcoming: upcoming.data,
        past: past.data,
        fromCache: upcoming.fromCache || past.fromCache,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        status: state.upcoming.isEmpty && state.past.isEmpty ? EventsStatus.error : EventsStatus.loaded,
        errorMessage: e.isNetworkError ? 'Нет соединения с сервером' : e.message,
      ));
    }
  }
}
