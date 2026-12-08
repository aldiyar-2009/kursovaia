import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/auth_repository.dart';
import 'auth_event.dart';
import 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _authRepository;

  AuthBloc({required AuthRepository authRepository})
      : _authRepository = authRepository,
        super(const AuthState()) {
    on<CheckAuthEvent>(_onCheckAuth);
    on<SmartNationLoginEvent>(_onLogin);
    on<LogoutEvent>(_onLogout);
    on<UpdateProfileEvent>(_onUpdateProfile);
    on<CreateGroupEvent>(_onCreateGroup);
    on<JoinGroupEvent>(_onJoinGroup);
    on<LeaveGroupEvent>(_onLeaveGroup);
    on<LoadGroupInfoEvent>(_onLoadGroupInfo);
  }

  String _message(Object e) => e is ApiException ? e.message : e.toString();

  Future<void> _onCheckAuth(CheckAuthEvent event, Emitter<AuthState> emit) async {
    try {
      final user = await _authRepository.getSessionUser();
      if (user == null) {
        emit(state.copyWith(status: AuthStatus.unauthenticated, clearUser: true, clearGroup: true));
        return;
      }
      emit(state.copyWith(status: AuthStatus.authenticated, user: user));
      add(LoadGroupInfoEvent());
    } catch (e) {
      emit(state.copyWith(status: AuthStatus.error, errorMessage: _message(e)));
    }
  }

  Future<void> _onLogin(SmartNationLoginEvent event, Emitter<AuthState> emit) async {
    emit(state.copyWith(status: AuthStatus.loading));
    try {
      final result = await _authRepository.loginSmartNation(login: event.login, password: event.password);
      emit(state.copyWith(
        status: AuthStatus.authenticated,
        user: result.user,
        group: result.group,
        clearGroup: result.group == null,
        successMessage: result.group != null
            ? 'Добро пожаловать! Вы в группе ${result.group!.name}'
            : 'Добро пожаловать!',
      ));
    } catch (e) {
      emit(state.copyWith(status: AuthStatus.unauthenticated, errorMessage: _message(e)));
    }
  }

  Future<void> _onLogout(LogoutEvent event, Emitter<AuthState> emit) async {
    await _authRepository.logout();
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  Future<void> _onUpdateProfile(UpdateProfileEvent event, Emitter<AuthState> emit) async {
    try {
      final updated = await _authRepository.updateProfile(event.fullName);
      emit(state.copyWith(user: updated, successMessage: 'Профиль обновлен'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onCreateGroup(CreateGroupEvent event, Emitter<AuthState> emit) async {
    try {
      final group = await _authRepository.createGroup(event.groupName);
      final user = await _authRepository.getCurrentUser();
      emit(state.copyWith(user: user, group: group, successMessage: 'Группа «${group.name}» создана'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onJoinGroup(JoinGroupEvent event, Emitter<AuthState> emit) async {
    try {
      final group = await _authRepository.joinGroup(event.inviteCode);
      final user = await _authRepository.getCurrentUser();
      emit(state.copyWith(user: user, group: group, successMessage: 'Вы вступили в группу «${group.name}»'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onLeaveGroup(LeaveGroupEvent event, Emitter<AuthState> emit) async {
    try {
      final user = await _authRepository.leaveGroup();
      emit(state.copyWith(user: user, clearGroup: true, successMessage: 'Вы покинули группу'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onLoadGroupInfo(LoadGroupInfoEvent event, Emitter<AuthState> emit) async {
    try {
      final group = await _authRepository.getMyGroup();
      final user = await _authRepository.getCurrentUser();
      emit(state.copyWith(user: user, group: group, clearGroup: group == null, groupFromCache: false));
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        // Токен больше не действует — просим войти заново.
        await _authRepository.logout();
        emit(const AuthState(status: AuthStatus.unauthenticated, errorMessage: 'Сессия истекла, войдите снова'));
      } else {
        emit(state.copyWith(groupFromCache: true));
      }
    } catch (_) {}
  }
}
