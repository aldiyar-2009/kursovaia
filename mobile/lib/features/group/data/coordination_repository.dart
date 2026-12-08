import 'package:dio/dio.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/features/group/data/group_repository.dart';

/// A window in which the selected members have no classes.
class FreeSlot {
  /// `YYYY-MM-DD`.
  final String date;

  /// `HH:mm`.
  final String start;
  final String end;
  final int freeCount;
  final int total;

  const FreeSlot({
    required this.date,
    required this.start,
    required this.end,
    required this.freeCount,
    required this.total,
  });

  bool get everyoneFree => freeCount >= total;

  /// Local start of the window.
  DateTime get startsAt => DateTime.parse('${date}T$start:00');

  factory FreeSlot.fromJson(Map<String, dynamic> json) => FreeSlot(
        date: (json['date'] as String?) ?? '',
        start: (json['start'] as String?) ?? '',
        end: (json['end'] as String?) ?? '',
        freeCount: (json['free_count'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
      );
}

class FreeTimeResult {
  final List<FreeSlot> slots;

  /// Members without a timetable on the server: they count as free, so the
  /// result is less reliable for them.
  final List<GroupMember> withoutSchedule;

  /// The server did not search: fewer than two of the selected classmates
  /// have a timetable, so any window would give one person's timetable away.
  final bool tooFewSchedules;

  const FreeTimeResult({
    required this.slots,
    required this.withoutSchedule,
    this.tooFewSchedules = false,
  });
}

class SuggestedTeam {
  final List<GroupMember> members;
  final List<String> skills;
  /// Null for a team of one (nothing is shared).
  final int? sharedFreeHours;

  const SuggestedTeam({
    required this.members,
    required this.skills,
    required this.sharedFreeHours,
  });

  factory SuggestedTeam.fromJson(Map<String, dynamic> json) => SuggestedTeam(
        members: ((json['members'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GroupMember.fromJson)
            .toList(),
        skills: ((json['skills'] as List?) ?? const [])
            .whereType<String>()
            .toList(),
        sharedFreeHours: (json['shared_free_hours'] as num?)?.toInt(),
      );
}

class TeamSuggestion {
  final List<SuggestedTeam> teams;

  /// Seed of this line-up; another seed gives another one.
  final int seed;

  const TeamSuggestion({required this.teams, required this.seed});
}

enum CoordinationFailure { offline, invalid, generic }

class CoordinationException implements Exception {
  final CoordinationFailure failure;
  const CoordinationException(this.failure);

  factory CoordinationException.fromDio(DioException e) {
    final status = e.response?.statusCode;
    if (status == null) {
      return const CoordinationException(CoordinationFailure.offline);
    }
    if (status == 400) {
      return const CoordinationException(CoordinationFailure.invalid);
    }
    return const CoordinationException(CoordinationFailure.generic);
  }

  @override
  String toString() => 'CoordinationException($failure)';
}

/// Server-side group calculations: common free time and team suggestions.
/// Both need the timetables of other members, so they work only online.
class CoordinationRepository {
  final ApiClient apiClient;

  CoordinationRepository(this.apiClient);

  /// The server refuses fewer people: a result for two would reveal the
  /// other person's timetable.
  static const minFreeTimeMembers = 3;

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<FreeTimeResult> freeTime({
    required List<String> memberIds,
    required DateTime from,
    required DateTime to,
    required int durationMin,
  }) async {
    try {
      final res = await apiClient.dio.post<dynamic>(
        '/groups/free-time',
        data: {
          'member_ids': memberIds,
          'from': _date(from),
          'to': _date(to),
          'duration_min': durationMin,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return FreeTimeResult(
        slots: ((data['slots'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FreeSlot.fromJson)
            .toList(),
        withoutSchedule: ((data['without_schedule'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GroupMember.fromJson)
            .toList(),
        tooFewSchedules: data['too_few_schedules'] == true,
      );
    } on DioException catch (e) {
      throw CoordinationException.fromDio(e);
    }
  }

  Future<TeamSuggestion> suggestTeams({required int teamSize, int? seed}) async {
    try {
      final res = await apiClient.dio.post<dynamic>(
        '/groups/teams/suggest',
        data: {'team_size': teamSize, 'seed': ?seed},
      );
      final data = res.data as Map<String, dynamic>;
      return TeamSuggestion(
        teams: ((data['teams'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SuggestedTeam.fromJson)
            .toList(),
        seed: (data['seed'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      throw CoordinationException.fromDio(e);
    }
  }
}
