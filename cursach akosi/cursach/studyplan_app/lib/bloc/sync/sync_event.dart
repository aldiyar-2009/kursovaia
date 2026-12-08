import 'package:equatable/equatable.dart';

abstract class SyncEvent extends Equatable {
  const SyncEvent();
  @override
  List<Object?> get props => [];
}

class TriggerSyncEvent extends SyncEvent {
  final bool isSilent;
  const TriggerSyncEvent({this.isSilent = false});
  @override
  List<Object?> get props => [isSilent];
}

class CheckConnectivityEvent extends SyncEvent {}
