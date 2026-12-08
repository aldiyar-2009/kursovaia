/// One answer of a [Poll]. [votes] and [voters] are null until the results
/// are visible to the viewer; [voters] is also null in anonymous polls.
class PollOption {
  final String id;
  final String text;
  final int? votes;
  final List<String>? voters;

  const PollOption({
    required this.id,
    required this.text,
    this.votes,
    this.voters,
  });

  factory PollOption.fromJson(Map<String, dynamic> json) => PollOption(
        id: json['id']?.toString() ?? '',
        text: (json['text'] as String?) ?? '',
        votes: (json['votes'] as num?)?.toInt(),
        voters: (json['voters'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map((v) => (v['name'] as String?)?.trim() ?? '')
            .where((name) => name.isNotEmpty)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        if (votes != null) 'votes': votes,
        if (voters != null)
          'voters': [
            for (final name in voters!) {'name': name},
          ],
      };
}

/// A group poll as the server shows it to the current user.
class Poll {
  final String id;
  final String question;
  final String? authorId;
  final String? authorName;
  final bool isAnonymous;
  final bool isMultiple;

  /// When the poll closes by itself (epoch ms), if set.
  final int? closesAt;
  final int createdAt;
  final bool isClosed;
  final int votersCount;
  final int membersCount;
  final List<String> myOptionIds;

  /// True once the viewer has voted or the poll is closed.
  final bool resultsVisible;
  final List<PollOption> options;

  const Poll({
    required this.id,
    required this.question,
    this.authorId,
    this.authorName,
    this.isAnonymous = false,
    this.isMultiple = false,
    this.closesAt,
    this.createdAt = 0,
    this.isClosed = false,
    this.votersCount = 0,
    this.membersCount = 0,
    this.myOptionIds = const [],
    this.resultsVisible = false,
    this.options = const [],
  });

  bool get hasVoted => myOptionIds.isNotEmpty;

  /// Total number of votes over all options (for result bars).
  int get totalVotes =>
      options.fold<int>(0, (sum, option) => sum + (option.votes ?? 0));

  factory Poll.fromJson(Map<String, dynamic> json) => Poll(
        id: json['id']?.toString() ?? '',
        question: (json['question'] as String?) ?? '',
        authorId: json['author_id'] as String?,
        authorName: json['author_name'] as String?,
        isAnonymous: json['is_anonymous'] == true,
        isMultiple: json['is_multiple'] == true,
        closesAt: (json['closes_at'] as num?)?.toInt(),
        createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
        isClosed: json['is_closed'] == true,
        votersCount: (json['voters_count'] as num?)?.toInt() ?? 0,
        membersCount: (json['members_count'] as num?)?.toInt() ?? 0,
        myOptionIds: ((json['my_option_ids'] as List?) ?? const [])
            .map((id) => id.toString())
            .toList(),
        resultsVisible: json['results_visible'] == true,
        options: ((json['options'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PollOption.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'question': question,
        'author_id': authorId,
        'author_name': authorName,
        'is_anonymous': isAnonymous,
        'is_multiple': isMultiple,
        'closes_at': closesAt,
        'created_at': createdAt,
        'is_closed': isClosed,
        'voters_count': votersCount,
        'members_count': membersCount,
        'my_option_ids': myOptionIds,
        'results_visible': resultsVisible,
        'options': options.map((o) => o.toJson()).toList(),
      };
}

/// A poll being created.
class PollDraft {
  final String question;
  final List<String> options;
  final bool isAnonymous;
  final bool isMultiple;
  final DateTime? closesAt;

  const PollDraft({
    required this.question,
    required this.options,
    this.isAnonymous = false,
    this.isMultiple = false,
    this.closesAt,
  });

  Map<String, dynamic> toJson() => {
        'question': question.trim(),
        'options': options.map((o) => o.trim()).toList(),
        'is_anonymous': isAnonymous,
        'is_multiple': isMultiple,
        if (closesAt != null) 'closes_at': closesAt!.millisecondsSinceEpoch,
      };
}
