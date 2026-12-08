import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/status_label.dart';
import 'package:studyplan/features/polls/data/poll.dart';
import 'package:studyplan/features/polls/data/polls_repository.dart';
import 'package:studyplan/features/polls/presentation/widgets/poll_detail_sheet.dart';
import 'package:studyplan/features/polls/presentation/widgets/poll_form_sheet.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

String pollsFailureText(AppLocalizations l10n, PollsFailure failure) =>
    switch (failure) {
      PollsFailure.offline => l10n.polls_errorOffline,
      PollsFailure.closed => l10n.polls_errorClosed,
      PollsFailure.forbidden => l10n.polls_errorForbidden,
      PollsFailure.generic => l10n.polls_errorGeneric,
    };

/// Polls of the user's group: list, voting, creating.
///
/// The list comes from `GET /polls`; the last answer is shown while offline.
class PollsScreen extends StatefulWidget {
  final ApiClient apiClient;
  final String userId;

  const PollsScreen({super.key, required this.apiClient, required this.userId});

  @override
  State<PollsScreen> createState() => _PollsScreenState();
}

class _PollsScreenState extends State<PollsScreen> {
  late final PollsRepository _repo = PollsRepository(widget.apiClient);
  List<Poll>? _polls;
  PollsFailure? _error;

  @override
  void initState() {
    super.initState();
    _load(useCache: true);
  }

  Future<void> _load({bool useCache = false}) async {
    setState(() => _error = null);
    if (useCache && _polls == null) {
      final cached = await _repo.loadCached();
      if (!mounted) return;
      if (cached != null) setState(() => _polls = cached);
    }
    try {
      final fresh = await _repo.refresh();
      if (!mounted) return;
      setState(() => _polls = fresh);
    } on PollsException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.failure);
    }
  }

  void _replace(Poll poll) {
    setState(() {
      _polls = [
        for (final p in _polls ?? const <Poll>[]) p.id == poll.id ? poll : p,
      ];
    });
  }

  Future<void> _create() async {
    final created = await showPollFormSheet(context, _repo);
    if (created == null || !mounted) return;
    setState(() => _polls = [created, ...?_polls]);
    _load();
  }

  Future<void> _open(Poll poll) async {
    final result = await showPollDetailSheet(
      context,
      repository: _repo,
      poll: poll,
      userId: widget.userId,
    );
    if (result == null || !mounted) return;
    if (result.deleted) {
      setState(() => _polls = _polls?.where((p) => p.id != poll.id).toList());
    } else if (result.poll != null) {
      _replace(result.poll!);
    }
    _load();
  }

  String _subtitle(AppLocalizations l10n, String locale, Poll poll) {
    final closesAt = poll.closesAt;
    return [
      if (poll.isAnonymous) l10n.polls_anonymousTag,
      if (!poll.isClosed && closesAt != null)
        l10n.polls_until(
          DateFormat.MMMd(locale).add_Hm().format(
                DateTime.fromMillisecondsSinceEpoch(closesAt),
              ),
        ),
      l10n.polls_votedOf(poll.votersCount, poll.membersCount),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final polls = _polls;
    final Widget body;
    if (polls == null) {
      body = _error == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pollsFailureText(l10n, _error!),
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium!.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _load, child: Text(l10n.common_retry)),
                  ],
                ),
              ),
            );
    } else if (polls.isEmpty) {
      body = EmptyState(
        title: l10n.polls_emptyTitle,
        message: l10n.polls_emptyMessage,
        actionLabel: l10n.polls_create,
        onAction: _create,
      );
    } else {
      final locale = Localizations.localeOf(context).toString();
      body = RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: contentPadding(constraints.maxWidth, top: 8, bottom: 32),
            children: [
              if (_error != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.polls_offlineCached,
                        style: context.text.bodySmall,
                      ),
                    ),
                    TextButton(onPressed: _load, child: Text(l10n.common_retry)),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              ListGroup(
                children: [
                  for (final poll in polls)
                    ListRow(
                      key: ValueKey('poll_${poll.id}'),
                      title: poll.question,
                      subtitle: _subtitle(l10n, locale, poll),
                      trailing: StatusLabel(
                        text: poll.isClosed
                            ? l10n.polls_statusClosed
                            : poll.hasVoted
                                ? l10n.polls_statusVoted
                                : l10n.polls_statusOpen,
                        tone: poll.isClosed || poll.hasVoted
                            ? StatusTone.neutral
                            : StatusTone.success,
                      ),
                      onTap: () => _open(poll),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: ContentAppBar(
        title: Text(l10n.polls_title),
        actions: [
          IconButton(
            tooltip: l10n.polls_create,
            icon: const Icon(Icons.add),
            onPressed: _create,
          ),
        ],
      ),
      body: body,
    );
  }
}
