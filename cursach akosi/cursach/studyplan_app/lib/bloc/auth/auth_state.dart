import 'package:equatable/equatable.dart';
import '../../data/models/user_model.dart';
import '../../data/models/group_model.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthState extends Equatable {
  final AuthStatus status;
  final UserModel? user;
  final GroupModel? group;
  final bool groupFromCache; // нет сети — показана сохранённая группа
  final String? errorMessage;
  final String? successMessage;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.group,
    this.groupFromCache = false,
    this.errorMessage,
    this.successMessage,
  });

  bool get isAuthenticated => user != null;
  bool get hasGroup => group != null || (user != null && user!.groupId != null);

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    bool clearUser = false,
    GroupModel? group,
    bool clearGroup = false,
    bool? groupFromCache,
    String? errorMessage,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      group: clearGroup ? null : (group ?? this.group),
      groupFromCache: groupFromCache ?? this.groupFromCache,
      // Сообщения одноразовые: без явной передачи сбрасываются.
      errorMessage: clearError ? null : errorMessage,
      successMessage: clearSuccess ? null : successMessage,
    );
  }

  @override
  List<Object?> get props => [status, user, group, groupFromCache, errorMessage, successMessage];
}
