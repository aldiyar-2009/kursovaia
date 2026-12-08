import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/api_constants.dart';
import '../../core/database/cache_store.dart';
import '../../core/database/database_helper.dart';
import '../../core/network/api_client.dart';
import '../models/user_model.dart';
import '../models/group_model.dart';

class AuthRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;
  final CacheStore _cache;
  final Uuid _uuid = const Uuid();

  AuthRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
    CacheStore? cache,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient(),
        _cache = cache ?? CacheStore(dbHelper: dbHelper);

  /// Сохранённая сессия (null — нужно войти через SmartNation).
  Future<UserModel?> getSessionUser() async {
    final db = await _dbHelper.database;
    final maps = await db.query('user_session', where: 'is_guest = 0', limit: 1);
    if (maps.isEmpty) return null;
    final user = UserModel.fromMap(maps.first);
    if (user.token != null) _apiClient.setToken(user.token);
    return user;
  }

  /// Текущий пользователь (экраны приложения доступны только после входа).
  Future<UserModel> getCurrentUser() async {
    final user = await getSessionUser();
    if (user == null) throw StateError('Пользователь не вошёл в систему');
    return user;
  }

  Future<void> _saveUser(UserModel user) async {
    final db = await _dbHelper.database;
    await db.delete('user_session');
    await db.insert('user_session', user.toMap());
  }

  /// Вход через SmartNation: сервер проверяет логин/пароль на портале колледжа,
  /// создаёт аккаунт и сразу добавляет студента в группу его учебной группы.
  Future<({UserModel user, GroupModel? group})> loginSmartNation({
    required String login,
    required String password,
  }) async {
    // Локальные данные (если были) остаются за этим id.
    final db = await _dbHelper.database;
    final previous = await db.query('user_session', limit: 1);
    final guestId = previous.isNotEmpty ? previous.first['id'] as String : _uuid.v4();

    final response = await _apiClient.post(
      ApiConstants.smartnationLoginEndpoint,
      {'login': login.trim(), 'password': password, 'guest_id': guestId},
      timeout: const Duration(seconds: 45), // портал колледжа бывает медленным
    );

    final token = response['token'] as String;
    _apiClient.setToken(token);
    final user = UserModel.fromJson(response['user'] as Map<String, dynamic>, token: token);

    // Если сервер выдал другой id — переносим локальные записи на него.
    if (user.id != guestId) {
      for (final table in ['subjects', 'lessons', 'deadlines']) {
        await db.update(table, {'user_id': user.id}, where: 'user_id = ?', whereArgs: [guestId]);
      }
    }
    await _saveUser(user);
    await db.delete('sync_meta', where: 'key = ?', whereArgs: ['last_sync_at']);

    GroupModel? group;
    if (response['group'] != null) {
      group = GroupModel.fromJson(response['group'] as Map<String, dynamic>);
      await db.insert('groups', group.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    return (user: user, group: group);
  }

  /// Обновление имени профиля
  Future<UserModel> updateProfile(String fullName) async {
    final currentUser = await getCurrentUser();
    final response = await _apiClient.patch(ApiConstants.meEndpoint, {'full_name': fullName});
    final updated = UserModel.fromJson(response['user'] as Map<String, dynamic>, token: currentUser.token);
    await _saveUser(updated);
    return updated;
  }

  Future<UserModel> _setGroup(GroupModel? group) async {
    final db = await _dbHelper.database;
    if (group != null) {
      await db.insert('groups', group.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    final currentUser = await getCurrentUser();
    final updatedUser = currentUser.copyWith(
      groupId: group?.id,
      clearGroup: group == null,
      updatedAt: DateTime.now(),
    );
    await _saveUser(updatedUser);
    await _cache.removePrefix('group:');
    return updatedUser;
  }

  /// Создать группу вручную (все участники равны, ролей нет)
  Future<GroupModel> createGroup(String name) async {
    final response = await _apiClient.post(ApiConstants.groupsEndpoint, {'name': name});
    final group = GroupModel.fromJson(response['group'] as Map<String, dynamic>);
    await _setGroup(group);
    return group;
  }

  /// Вступить в группу по коду приглашения
  Future<GroupModel> joinGroup(String inviteCode) async {
    final response = await _apiClient.post(ApiConstants.joinGroupEndpoint, {'invite_code': inviteCode});
    final group = GroupModel.fromJson(response['group'] as Map<String, dynamic>);
    await _setGroup(group);
    return group;
  }

  /// Покинуть группу
  Future<UserModel> leaveGroup() async {
    await _apiClient.post(ApiConstants.leaveGroupEndpoint, {});
    return _setGroup(null);
  }

  /// Информация о группе: сначала сервер, без сети — сохранённая копия.
  Future<GroupModel?> getMyGroup() async {
    final currentUser = await getCurrentUser();
    final db = await _dbHelper.database;
    try {
      final response = await _apiClient.get(ApiConstants.myGroupEndpoint);
      if (response['group'] == null) {
        if (currentUser.groupId != null) await _setGroup(null);
        return null;
      }
      final group = GroupModel.fromJson(
        response['group'] as Map<String, dynamic>,
        membersCount: (response['members_count'] as num?)?.toInt(),
      );
      await db.insert('groups', group.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await _cache.put('group:members_count', group.membersCount);
      if (currentUser.groupId != group.id) await _setGroup(group);
      return group;
    } on ApiException catch (e) {
      if (!e.isNetworkError || currentUser.groupId == null) rethrow;
      final maps = await db.query('groups', where: 'id = ?', whereArgs: [currentUser.groupId]);
      if (maps.isEmpty) return null;
      final count = await _cache.get('group:members_count');
      return GroupModel.fromMap(maps.first, membersCount: (count?.value as num?)?.toInt() ?? 1);
    }
  }

  /// Выход из аккаунта: локальные данные очищаются, снова показывается вход SmartNation.
  Future<void> logout() async {
    _apiClient.setToken(null);
    await _dbHelper.clearAll();
  }
}
