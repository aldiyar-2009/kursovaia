import '../../core/constants/api_constants.dart';
import '../../core/database/cache_store.dart';
import '../../core/network/api_client.dart';
import '../models/college_models.dart';

/// Результат загрузки: данные + признак «показаны сохранённые данные (нет сети)».
class Loaded<T> {
  final T data;
  final bool fromCache;
  final DateTime? cachedAt;
  const Loaded(this.data, {this.fromCache = false, this.cachedAt});
}

/// Данные колледжа: оценки и задания SmartNation, расписание группы.
class CollegeRepository {
  final ApiClient _apiClient;
  final CacheStore _cache;

  static const _snapshotKey = 'college:snapshot';
  static const _timetableKey = 'college:timetable';

  CollegeRepository({required ApiClient apiClient, CacheStore? cache})
      : _apiClient = apiClient,
        _cache = cache ?? CacheStore();

  /// Сначала сервер; при ошибке сети — кэш. Другие ошибки пробрасываются.
  Future<Loaded<T>> _load<T>(
    String key,
    Future<dynamic> Function() fetch,
    T Function(dynamic json) parse,
  ) async {
    try {
      final json = await fetch();
      await _cache.put(key, json);
      return Loaded(parse(json));
    } on ApiException catch (e) {
      final cached = await _cache.get(key);
      if (cached == null || !e.isNetworkError) rethrow;
      return Loaded(parse(cached.value), fromCache: true, cachedAt: cached.updatedAt);
    }
  }

  /// Только сохранённые данные (мгновенный показ при запуске).
  Future<SnSnapshot?> cachedSnapshot() async {
    final cached = await _cache.get(_snapshotKey);
    return cached == null ? null : SnSnapshot.fromJson(cached.value as Map<String, dynamic>);
  }

  Future<List<CollegeLesson>> cachedTimetable() async {
    final cached = await _cache.get(_timetableKey);
    return cached == null ? [] : _parseLessons(cached.value);
  }

  /// Оценки, статистика и задания. refresh=true — заново собрать данные на портале.
  Future<Loaded<SnSnapshot>> getSnapshot({bool refresh = false}) {
    return _load(
      _snapshotKey,
      () async {
        final res = refresh
            ? await _apiClient.post(ApiConstants.snapshotRefreshEndpoint, {}, timeout: const Duration(seconds: 90))
            : await _apiClient.get(ApiConstants.snapshotEndpoint, timeout: const Duration(seconds: 90));
        return res['snapshot'];
      },
      (json) => SnSnapshot.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Расписание группы колледжа (все периоды семестра).
  Future<Loaded<List<CollegeLesson>>> getTimetable() {
    return _load(
      _timetableKey,
      () async => (await _apiClient.get(ApiConstants.timetableEndpoint))['lessons'],
      _parseLessons,
    );
  }

  static List<CollegeLesson> _parseLessons(dynamic json) =>
      ((json as List?) ?? []).map((l) => CollegeLesson.fromJson(l as Map<String, dynamic>)).toList();
}
