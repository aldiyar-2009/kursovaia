import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/features/polls/data/poll.dart';
import 'package:studyplan/features/polls/data/polls_repository.dart';
import 'package:studyplan/features/polls/presentation/screens/polls_screen.dart';

/// Limits enforced by the server (`polls.service.js`).
const kPollMinOptions = 2;
const kPollMaxOptions = 10;

/// Bottom sheet that creates a poll. [initialOptions] pre-fills the answers
/// (e.g. free time windows). Returns the created poll.
Future<Poll?> showPollFormSheet(
  BuildContext context,
  PollsRepository repository, {
  String? initialQuestion,
  List<String> initialOptions = const [],
}) {
  return showAppSheetCustom<Poll>(
    context,
    builder: (_) => _PollFormSheet(
      repository: repository,
      initialQuestion: initialQuestion,
      initialOptions: initialOptions,
    ),
  );
}

class _PollFormSheet extends StatefulWidget {
  final PollsRepository repository;
  final String? initialQuestion;
  final List<String> initialOptions;

  const _PollFormSheet({
    required this.repository,
    required this.initialQuestion,
    required this.initialOptions,
  });

  @override
  State<_PollFormSheet> createState() => _PollFormSheetState();
}

class _PollFormSheetState extends State<_PollFormSheet> {
  late final _question = TextEditingController(text: widget.initialQuestion);
  late final List<TextEditingController> _options = [
    for (final text in widget.initialOptions.take(kPollMaxOptions))
      TextEditingController(text: text),
    for (var i = widget.initialOptions.length; i < kPollMinOptions; i++)
      TextEditingController(),
  ];
  bool _anonymous = false;
  bool _multiple = false;

  /// Days until the poll closes; null = no deadline.
  int? _closeInDays;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _filledOptions => [
        for (final c in _options)
          if (c.text.trim().isNotEmpty) c.text.trim(),
      ];

  /// The same answer twice (ignoring case) is not a choice; the server
  /// refuses it too.
  bool get _hasDuplicates {
    final seen = <String>{};
    return _filledOptions.any((o) => !seen.add(o.toLowerCase()));
  }

  bool get _valid =>
      _question.text.trim().isNotEmpty &&
      _filledOptions.length >= kPollMinOptions &&
      !_hasDuplicates;

  Future<void> _submit() async {
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final days = _closeInDays;
      final poll = await widget.repository.create(PollDraft(
        question: _question.text,
        options: _filledOptions,
        isAnonymous: _anonymous,
        isMultiple: _multiple,
        closesAt: days == null ? null : DateTime.now().add(Duration(days: days)),
      ));
      navigator.pop(poll);
    } on PollsException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pollsFailureText(l10n, e.failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return AppSheetLayout(
      title: l10n.polls_createTitle,
      primaryAction: FilledButton(
        onPressed: _valid && !_busy ? _submit : null,
        child: Text(l10n.polls_createSubmit),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('poll_question'),
            controller: _question,
            label: l10n.polls_questionLabel,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            autofocus: widget.initialQuestion == null,
            maxLines: 2,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _options.length; i++) ...[
            AppTextField(
              key: ValueKey('poll_option_$i'),
              controller: _options[i],
              label: l10n.polls_optionLabel(i + 1),
              inputFormatters: [LengthLimitingTextInputFormatter(160)],
              onChanged: (_) => setState(() {}),
              suffix: _options.length > kPollMinOptions
                  ? IconButton(
                      tooltip: l10n.polls_removeOption,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        _options.removeAt(i).dispose();
                      }),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
          ],
          if (_hasDuplicates)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                l10n.polls_duplicateOptions,
                key: const ValueKey('poll_duplicates'),
                style: context.text.bodySmall!.copyWith(color: p.danger),
              ),
            ),
          if (_options.length < kPollMaxOptions)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () =>
                    setState(() => _options.add(TextEditingController())),
                child: Text(l10n.polls_addOption),
              ),
            ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.polls_anonymousSwitch),
            subtitle: Text(l10n.polls_anonymousHint),
            value: _anonymous,
            onChanged: (v) => setState(() => _anonymous = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.polls_multipleSwitch),
            value: _multiple,
            onChanged: (v) => setState(() => _multiple = v),
          ),
          const SizedBox(height: 8),
          Text(l10n.polls_deadlineLabel, style: context.text.bodySmall),
          const SizedBox(height: 8),
          FilterChipsRow<int?>(
            horizontalPadding: 0,
            items: [
              (null, l10n.polls_deadlineNone),
              for (final days in const [1, 3, 7])
                (days, l10n.polls_deadlineDays(days)),
            ],
            value: _closeInDays,
            onChanged: (days) => setState(() => _closeInDays = days),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: context.text.bodySmall!.copyWith(color: p.danger),
            ),
          ],
        ],
      ),
    );
  }
}
