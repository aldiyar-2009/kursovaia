import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/confirm_dialog.dart';
import 'package:studyplan/features/polls/data/poll.dart';
import 'package:studyplan/features/polls/data/polls_repository.dart';
import 'package:studyplan/features/polls/presentation/screens/polls_screen.dart';

/// What happened in the poll sheet: the poll changed ([poll]) or was deleted.
typedef PollSheetResult = ({Poll? poll, bool deleted});

/// Bottom sheet of one poll: options, the user's vote, results once visible,
/// and close / delete for the author. Returns null when nothing changed.
Future<PollSheetResult?> showPollDetailSheet(
  BuildContext context, {
  required PollsRepository repository,
  required Poll poll,
  required String userId,
}) {
  return showAppSheetCustom<PollSheetResult>(
    context,
    builder: (_) =>
        _PollDetailSheet(repository: repository, poll: poll, userId: userId),
  );
}

class _PollDetailSheet extends StatefulWidget {
  final PollsRepository repository;
  final Poll poll;
  final String userId;

  const _PollDetailSheet({
    required this.repository,
    required this.poll,
    required this.userId,
  });

  @override
  State<_PollDetailSheet> createState() => _PollDetailSheetState();
}

class _PollDetailSheetState extends State<_PollDetailSheet> {
  late Poll _poll = widget.poll;
  late Set<String> _selected = {..._poll.myOptionIds};
  bool _changed = false;
  bool _busy = false;
  String? _error;

  bool get _isAuthor => _poll.authorId == widget.userId;

  bool get _canSubmit =>
      !_poll.isClosed &&
      _selected.isNotEmpty &&
      !(_selected.length == _poll.myOptionIds.length &&
          _selected.containsAll(_poll.myOptionIds));

  void _toggle(String optionId) {
    if (_poll.isClosed || _busy) return;
    setState(() {
      if (_poll.isMultiple) {
        _selected.contains(optionId)
            ? _selected.remove(optionId)
            : _selected.add(optionId);
      } else {
        _selected = {optionId};
      }
    });
  }

  Future<void> _run(Future<Poll> Function() action) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() {
        _poll = updated;
        _selected = {...updated.myOptionIds};
        _changed = true;
      });
    } on PollsException catch (e) {
      if (mounted) setState(() => _error = pollsFailureText(l10n, e.failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.polls_deleteConfirmTitle),
        content: Text(l10n.polls_deleteConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            child: Text(l10n.common_delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.delete(_poll.id);
      navigator.pop((poll: null, deleted: true));
    } on PollsException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pollsFailureText(l10n, e.failure);
      });
    }
  }

  /// Closing cannot be undone (the API has no «reopen»): ask first.
  Future<void> _closePoll() async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l10n.polls_closeConfirmTitle,
      message: l10n.polls_closeConfirmMessage,
      confirmLabel: l10n.polls_close,
    );
    if (!ok || !mounted) return;
    await _run(() => widget.repository.close(_poll.id));
  }

  void _close() => Navigator.of(context)
      .pop(_changed ? (poll: _poll, deleted: false) : null);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final poll = _poll;
    final total = poll.totalVotes;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AppSheetLayout(
        title: l10n.polls_sheetTitle,
        onClose: _close,
        primaryAction: poll.isClosed
            ? null
            : FilledButton(
                onPressed: _canSubmit && !_busy
                    ? () => _run(
                          () => widget.repository
                              .vote(poll.id, _selected.toList()),
                        )
                    : null,
                child: Text(
                  poll.hasVoted ? l10n.polls_changeVote : l10n.polls_vote,
                ),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(poll.question, style: context.text.titleMedium),
            const SizedBox(height: 4),
            Text(
              [
                if ((poll.authorName ?? '').isNotEmpty) poll.authorName!,
                if (poll.isAnonymous) l10n.polls_anonymousTag,
                if (poll.isMultiple) l10n.polls_multipleTag,
                if (poll.isClosed) l10n.polls_statusClosed,
                if (!poll.isClosed && poll.closesAt != null)
                  l10n.polls_until(
                    DateFormat.MMMd(
                      Localizations.localeOf(context).toString(),
                    ).add_Hm().format(
                      DateTime.fromMillisecondsSinceEpoch(poll.closesAt!),
                    ),
                  ),
                l10n.polls_votedOf(poll.votersCount, poll.membersCount),
              ].join(' · '),
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final option in poll.options)
              _OptionRow(
                key: ValueKey('poll_option_${option.id}'),
                option: option,
                multiple: poll.isMultiple,
                selected: _selected.contains(option.id),
                enabled: !poll.isClosed && !_busy,
                share: poll.resultsVisible && total > 0
                    ? (option.votes ?? 0) / total
                    : null,
                onTap: () => _toggle(option.id),
              ),
            if (!poll.isClosed && poll.hasVoted && !_canSubmit) ...[
              const SizedBox(height: 8),
              Text(
                l10n.polls_changeVoteHint,
                key: const ValueKey('poll_change_hint'),
                style: context.text.bodySmall,
              ),
            ],
            if (!poll.resultsVisible) ...[
              const SizedBox(height: 8),
              Text(l10n.polls_resultsHidden, style: context.text.bodySmall),
            ],
            if (poll.isAnonymous) ...[
              const SizedBox(height: 8),
              Text(l10n.polls_anonymousHint, style: context.text.bodySmall),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: context.text.bodySmall!.copyWith(color: p.danger),
              ),
            ],
            if (_isAuthor) ...[
              const SizedBox(height: 12),
              Wrap(
                children: [
                  if (!poll.isClosed)
                    TextButton(
                      onPressed: _busy ? null : _closePoll,
                      child: Text(l10n.polls_close),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _delete,
                    style: TextButton.styleFrom(foregroundColor: p.danger),
                    child: Text(l10n.common_delete),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final PollOption option;
  final bool multiple;
  final bool selected;
  final bool enabled;

  /// Share of all votes (0..1) when results are visible.
  final double? share;
  final VoidCallback onTap;

  const _OptionRow({
    super.key,
    required this.option,
    required this.multiple,
    required this.selected,
    required this.enabled,
    required this.share,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final voters = option.voters ?? const <String>[];
    final icon = multiple
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : (selected
            ? Icons.radio_button_checked
            : Icons.radio_button_unchecked);
    return Semantics(
      selected: selected,
      button: enabled,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? p.primary : p.textTertiary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(option.text, style: context.text.bodyMedium),
                  ),
                  if (option.votes != null)
                    Text(
                      '${option.votes}',
                      style: context.text.bodyMedium!.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                ],
              ),
              if (share != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 4,
                    backgroundColor: p.surfaceMuted,
                    color: p.primary,
                  ),
                ),
              ],
              if (voters.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(voters.join(', '), style: context.text.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
