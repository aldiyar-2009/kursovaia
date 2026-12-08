import 'dart:typed_data';
import '../../core/constants/api_constants.dart';
import '../../core/database/cache_store.dart';
import '../../core/network/api_client.dart';
import '../models/group_models.dart';
import 'college_repository.dart' show Loaded;

/// Участники, общие ДЗ, чат и материалы группы. Без ролей: добавлять может любой участник.
class GroupRepository {
  final ApiClient _apiClient;
  final CacheStore _cache;

  static const _base = ApiConstants.myGroupEndpoint;
  static const _lastSeenHomeworkKey = 'group:last_seen_homework_message';

  GroupRepository({required ApiClient apiClient, CacheStore? cache})
      : _apiClient = apiClient,
        _cache = cache ?? CacheStore();

  Future<Loaded<List<T>>> _list<T>(
    String key,
    String path,
    String field,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final list = (await _apiClient.get(path))[field] as List;
      await _cache.put(key, list);
      return Loaded(list.map((e) => parse(e as Map<String, dynamic>)).toList());
    } on ApiException catch (e) {
      final cached = await _cache.get(key);
      if (cached == null || !e.isNetworkError) rethrow;
      return Loaded(
        (cached.value as List).map((e) => parse(e as Map<String, dynamic>)).toList(),
        fromCache: true,
        cachedAt: cached.updatedAt,
      );
    }
  }

  Future<Loaded<List<GroupMember>>> getMembers() =>
      _list('group:members', '$_base/members', 'members', GroupMember.fromJson);

  // ---------------------------------------------------------------- ДЗ

  Future<Loaded<List<GroupHomework>>> getHomework() =>
      _list('group:homework', '$_base/homework', 'homework', GroupHomework.fromJson);

  Future<GroupHomework> createHomework({
    required String title,
    String? subjectTitle,
    String? description,
    required DateTime dueDate,
  }) async {
    final res = await _apiClient.post('$_base/homework', {
      'title': title,
      'subject_title': subjectTitle,
      'description': description,
      'due_date': dueDate.toUtc().toIso8601String(),
    });
    return GroupHomework.fromJson(res['homework'] as Map<String, dynamic>);
  }

  Future<void> deleteHomework(String id) => _apiClient.delete('$_base/homework/$id');

  // ---------------------------------------------------------------- Чат

  /// Последние сообщения (afterId == null) или новые после afterId.
  Future<Loaded<List<GroupMessage>>> getMessages({int? afterId}) async {
    if (afterId != null) {
      final list = (await _apiClient.get('$_base/messages?after=$afterId'))['messages'] as List;
      return Loaded(list.map((e) => GroupMessage.fromJson(e as Map<String, dynamic>)).toList());
    }
    return _list('group:messages', '$_base/messages', 'messages', GroupMessage.fromJson);
  }

  Future<GroupMessage> sendMessage(String body) async {
    final res = await _apiClient.post('$_base/messages', {'body': body});
    return GroupMessage.fromJson(res['message'] as Map<String, dynamic>);
  }

  /// Новые ДЗ от одногруппников с прошлой проверки (для уведомления).
  /// При первом вызове только запоминает последнее сообщение.
  Future<List<GroupMessage>> takeNewHomeworkMessages() async {
    final seen = (await _cache.get(_lastSeenHomeworkKey))?.value as int?;
    final messages = (await getMessages(afterId: seen ?? 0)).data;
    if (messages.isEmpty) return [];
    await _cache.put(_lastSeenHomeworkKey, messages.last.id);
    if (seen == null) return [];
    return messages.where((m) => m.isHomework && !m.isMine && !(m.homework?.isDeleted ?? false)).toList();
  }

  /// Пометить сообщения как просмотренные (открыт чат).
  Future<void> markSeen(int lastMessageId) => _cache.put(_lastSeenHomeworkKey, lastMessageId);

  // ---------------------------------------------------------------- Материалы

  Future<Loaded<List<GroupMaterial>>> getMaterials() =>
      _list('group:materials', '$_base/materials', 'materials', GroupMaterial.fromJson);

  Future<GroupMaterial> uploadMaterial({required Uint8List bytes, required String fileName}) async {
    final res = await _apiClient.upload('$_base/materials', bytes: bytes, fileName: fileName);
    return GroupMaterial.fromJson(res['material'] as Map<String, dynamic>);
  }

  Future<Uint8List> downloadMaterial(String id) => _apiClient.download('$_base/materials/$id/download');

  Future<void> deleteMaterial(String id) => _apiClient.delete('$_base/materials/$id');
}
