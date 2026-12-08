import '../../core/constants/api_constants.dart';
import '../../core/database/cache_store.dart';
import '../../core/network/api_client.dart';
import '../models/event_model.dart';
import 'college_repository.dart' show Loaded;

/// Мероприятия университета: «Скоро» и «Прошедшие».
class EventsRepository {
  final ApiClient _apiClient;
  final CacheStore _cache;

  EventsRepository({required ApiClient apiClient, CacheStore? cache})
      : _apiClient = apiClient,
        _cache = cache ?? CacheStore();

  /// scope: 'upcoming' | 'past'
  Future<Loaded<List<EventModel>>> getEvents(String scope) async {
    final key = 'events:$scope';
    try {
      final res = await _apiClient.get('${ApiConstants.eventsEndpoint}?scope=$scope&limit=100');
      final list = res['events'] as List;
      await _cache.put(key, list);
      return Loaded(_parse(list));
    } on ApiException catch (e) {
      final cached = await _cache.get(key);
      if (cached == null || !e.isNetworkError) rethrow;
      return Loaded(_parse(cached.value), fromCache: true, cachedAt: cached.updatedAt);
    }
  }

  static List<EventModel> _parse(dynamic list) =>
      (list as List).map((e) => EventModel.fromJson(e as Map<String, dynamic>)).toList();
}
