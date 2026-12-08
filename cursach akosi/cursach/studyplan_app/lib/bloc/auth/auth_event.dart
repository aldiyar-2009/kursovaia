import 'package:equatable/equatable.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object?> get props => [];
}

class CheckAuthEvent extends AuthEvent {}

/// Вход по логину (ИИН) и паролю SmartNation.
class SmartNationLoginEvent extends AuthEvent {
  final String login;
  final String password;

  const SmartNationLoginEvent({required this.login, required this.password});

  @override
  List<Object?> get props => [login, password];
}

class LogoutEvent extends AuthEvent {}

class UpdateProfileEvent extends AuthEvent {
  final String fullName;

  const UpdateProfileEvent(this.fullName);

  @override
  List<Object?> get props => [fullName];
}

class CreateGroupEvent extends AuthEvent {
  final String groupName;

  const CreateGroupEvent(this.groupName);

  @override
  List<Object?> get props => [groupName];
}

class JoinGroupEvent extends AuthEvent {
  final String inviteCode;

  const JoinGroupEvent(this.inviteCode);

  @override
  List<Object?> get props => [inviteCode];
}

class LeaveGroupEvent extends AuthEvent {}

class LoadGroupInfoEvent extends AuthEvent {}
