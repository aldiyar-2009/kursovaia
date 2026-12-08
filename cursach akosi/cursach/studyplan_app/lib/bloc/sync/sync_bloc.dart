import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/group_repository.dart';
import '../../data/repositories/sync_repository.dart';
import 'sync_event.dart';
import 'sync_state.dart';

class SyncBloc extends Bloc<SyncEvent, SyncState> {
  final SyncRepository _syncRepository;
  final AuthRepository _authRepository;
  final GroupRepository? _groupRepository;
  final Connectivity _connectivity;
  StreamSubscription? _connectivitySubscription;
  Timer? _periodicSync;

  SyncBloc({
    required SyncRepository syncRepository,
    required AuthRepository authRepository,
    GroupRepository? groupRepository,
    Connectivity? connectivity,
  })  : _syncRepository = syncRepository,
        _authRepository = authRepository,
        _groupRepository = groupRepository,
        _connectivity = connectivity ?? Connectivity(),
        super(const SyncState()) {
    on<TriggerSyncEvent>(_onTriggerSync);
    on<CheckConnectivityEvent>(_onCheckConnectivity);

    // Мониторинг сети connectivity_plus: при появлении сети запускаем автосинхронизацию
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((results) {
      final isConnected = results.any((r) => r != ConnectivityResult.none);
      add(CheckConnectivityEvent());
      if (isConnected) {
        add(const TriggerSyncEvent(isSilent: true));
      }
    });

    // Пока приложение открыто — тихая синхронизация раз в 2 минуты (новые ДЗ группы, дедлайны).
    _periodicSync = Timer.periodic(const Duration(minutes: 2), (_) => add(const TriggerSyncEvent(isSilent: true)));

    add(CheckConnectivityEvent());
  }

  Future<void> _onCheckConnectivity(CheckConnectivityEvent event, Emitter<SyncState> emit) async {
    // При первом вызове подтягиваем время последней синхронизации из БД.
    if (state.lastSyncAt == null) {
      emit(state.copyWith(lastSyncAt: await _syncRepository.getLastSyncAt()));
    }
    try {
      final results = await _connectivity.checkConnectivity();
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      emit(state.copyWith(isOnline: isOnline));
    } catch (_) {
      emit(state.copyWith(isOnline: true));
    }
  }

  Future<void> _onTriggerSync(TriggerSyncEvent event, Emitter<SyncState> emit) async {
    if (state.status == SyncStatus.syncing) return;

    final user = await _authRepository.getSessionUser();
    if (user == null || user.token == null) return;

    emit(state.copyWith(status: SyncStatus.syncing, clearError: true));

    final result = await _syncRepository.performSync(user);

    if (result.success) {
      await _notifyNewGroupHomework(user.groupId);
      emit(state.copyWith(
        status: SyncStatus.success,
        lastSyncAt: result.serverTime.toIso8601String(),
        acceptedCount: result.acceptedCount,
        conflictsCount: result.conflictsCount,
        pulledCount: result.pulledCount,
        message: 'Синхронизация завершена (отправлено: ${result.acceptedCount}, получено: ${result.pulledCount})',
      ));
    } else {
      emit(state.copyWith(
        status: SyncStatus.error,
        errorMessage: event.isSilent ? null : 'Синхронизация не удалась: ${result.error}',
      ));
    }
  }

  /// Одногруппник добавил ДЗ → локальное уведомление с предложением добавить в дедлайны.
  Future<void> _notifyNewGroupHomework(String? groupId) async {
    final repo = _groupRepository;
    if (groupId == null || repo == null) return;
    try {
      final fresh = await repo.takeNewHomeworkMessages();
      for (final m in fresh) {
        final hw = m.homework!;
        await NotificationService.instance.showNotification(
          title: 'Новое ДЗ в группе: ${hw.title}',
          body: '${m.authorName} добавил(а) задание до ${AppDateUtils.formatDateTime(hw.dueDate)}. '
              'Откройте чат группы, чтобы добавить его в свои дедлайны.',
          important: true,
        );
      }
    } catch (_) {}
  }

  @override
  Future<void> close() {
    _connectivitySubscription?.cancel();
    _periodicSync?.cancel();
    return super.close();
  }
}
