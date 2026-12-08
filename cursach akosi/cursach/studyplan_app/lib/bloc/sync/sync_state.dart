import 'package:equatable/equatable.dart';

enum SyncStatus { idle, syncing, success, error }

class SyncState extends Equatable {
  final SyncStatus status;
  final bool isOnline;
  final String? lastSyncAt;
  final int acceptedCount;
  final int conflictsCount;
  final int pulledCount;
  final String? message;
  final String? errorMessage;

  const SyncState({
    this.status = SyncStatus.idle,
    this.isOnline = true,
    this.lastSyncAt,
    this.acceptedCount = 0,
    this.conflictsCount = 0,
    this.pulledCount = 0,
    this.message,
    this.errorMessage,
  });

  SyncState copyWith({
    SyncStatus? status,
    bool? isOnline,
    String? lastSyncAt,
    int? acceptedCount,
    int? conflictsCount,
    int? pulledCount,
    String? message,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncState(
      status: status ?? this.status,
      isOnline: isOnline ?? this.isOnline,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      acceptedCount: acceptedCount ?? this.acceptedCount,
      conflictsCount: conflictsCount ?? this.conflictsCount,
      pulledCount: pulledCount ?? this.pulledCount,
      message: message ?? this.message,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        isOnline,
        lastSyncAt,
        acceptedCount,
        conflictsCount,
        pulledCount,
        message,
        errorMessage,
      ];
}
