import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/features/polls/data/poll.dart';

enum PollsFailure { offline, closed, forbidden, generic }

class PollsException implements Exception {
  final PollsFailure failure;
  const PollsException(this.failure);

  factory PollsException.fromDio(DioException e) {
    final status = e.response?.statusCode;
    if (status == null) return const PollsException(PollsFailure.offline);
    if (status == 409) return const PollsException(PollsFailure.closed);
    if (status == 403) return const PollsException(PollsFailure.forbidden);
    return const PollsException(PollsFailure.generic);
  }

  @override
  String toString() => 'PollsException($failure)';
}

/// Group polls over REST (`/polls`). Votes are counted by the server, so
/// voting and creating need a connection; the last list is cached in
/// SharedPreferences for reading offline.
class PollsRepository {
  final ApiClient apiClient;

  PollsRepository(this.apiClient);

  /// Removed on logout (see `kSessionPrefsKeys`).
  static const cacheKey = 'polls_cache';

  Future<List<Poll>?> loadCached() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cacheKey);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(Poll.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCache(List<Poll> polls) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      cacheKey,
      jsonEncode(polls.map((p) => p.toJson()).toList()),
    );
  }

  /// `GET /polls`; the result replaces the cache.
  Future<List<Poll>> refresh() async {
    try {
      final res = await apiClient.dio.get<dynamic>('/polls');
      final polls = (((res.data as Map<String, dynamic>)['polls'] as List?) ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(Poll.fromJson)
          .toList();
      await _saveCache(polls);
      return polls;
    } on DioException catch (e) {
      throw PollsException.fromDio(e);
    }
  }

  Future<Poll> _send(String path, [Object? body]) async {
    try {
      final res = await apiClient.dio.post<dynamic>(path, data: body);
      return Poll.fromJson(
        (res.data as Map<String, dynamic>)['poll'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw PollsException.fromDio(e);
    }
  }

  Future<Poll> create(PollDraft draft) => _send('/polls', draft.toJson());

  /// Casts the vote, replacing an earlier one.
  Future<Poll> vote(String pollId, List<String> optionIds) =>
      _send('/polls/$pollId/vote', {'option_ids': optionIds});

  Future<Poll> close(String pollId) => _send('/polls/$pollId/close');

  Future<void> delete(String pollId) async {
    try {
      await apiClient.dio.delete<dynamic>('/polls/$pollId');
    } on DioException catch (e) {
      throw PollsException.fromDio(e);
    }
  }
}
