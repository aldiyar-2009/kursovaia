import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/task_dao.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/core/widgets/ui/segmented_toggle.dart';
import 'package:studyplan/features/group/data/coordination_repository.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/group/domain/meeting_options.dart';
import 'package:studyplan/features/polls/data/polls_repository.dart';
import 'package:studyplan/features/polls/presentation/screens/polls_screen.dart';
import 'package:studyplan/features/polls/presentation/widgets/poll_form_sheet.dart';
import 'package:uuid/uuid.dart';

/// How many meeting times may be put to a vote at once.
const int kMaxSlotsInPoll = 5;
const int kMinSlotsInPoll = 2;

/// Finds windows when the selected members have no classes. The server does
/// the calculation from everyone's timetable and returns only the windows;
/// the user then picks a concrete meeting time inside a window and either
/// puts several of them to a vote or publishes a group task.
class FreeTimeScreen extends StatefulWidget {
  final AppDatabase db;
  final ApiClient apiClient;
  final String userId;
  final String groupId;
  final List<GroupMember> members;

  /// Current time: the default search range and the cut-off for windows
  /// that are already over. `DateTime.now` by default.
  final DateTime Function() now;

  const FreeTimeScreen({
    super.key,
    required this.db,
    required this.apiClient,
    required this.userId,
    required this.groupId,
    required this.members,
    this.now = DateTime.now,
  });

  @override
  State<FreeTimeScreen> createState() => _FreeTimeScreenState();
}

class _FreeTimeScreenState extends State<FreeTimeScreen> {
  late final CoordinationRepository _repo =
      CoordinationRepository(widget.apiClient);
  late final Set<String> _memberIds = {for (final m in widget.members) m.id};

  /// 0 — the next 7 days, 1 — the 7 days after them.
  int _week = 0;
  int _durationMin = 90;
  bool _busy = false;
  CoordinationFailure? _error;
  FreeTimeResult? _result;

  /// Windows of [_result] that are not over yet, and the meeting length they
  /// were searched for.
  List<FreeSlot> _slots = const [];
  int _resultDurationMin = 90;

  /// Meeting times chosen for the poll, in the order they were added.
  final List<MeetingOption> _picked = [];

  /// Meeting times already published as a group task (no second copy).
  final Set<MeetingOption> _tasked = {};

  bool get _enoughMembers =>
      _memberIds.length >= CoordinationRepository.minFreeTimeMembers;

  Future<void> _find() async {
    final today = widget.now();
    final from = DateTime(today.year, today.month, today.day + _week * 7);
    final durationMin = _durationMin;
    setState(() {
      _busy = true;
      _error = null;
      _picked.clear();
    });
    try {
      final result = await _repo.freeTime(
        memberIds: _memberIds.toList(),
        from: from,
        to: DateTime(from.year, from.month, from.day + 6),
        durationMin: durationMin,
      );
      if (mounted) {
        setState(() {
          _result = result;
          _resultDurationMin = durationMin;
          _slots = upcomingSlots(result.slots, durationMin, widget.now());
        });
      }
    } on CoordinationException catch (e) {
      if (mounted) setState(() => _error = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dayLabel(String locale, String date) =>
      DateFormat('EEE, d MMM', locale).format(DateTime.parse(date));

  String _slotTitle(String locale, FreeSlot slot) =>
      '${_dayLabel(locale, slot.date)} · ${slot.start}–${slot.end}';

  String _optionTitle(String locale, MeetingOption option) =>
      '${_dayLabel(locale, option.date)} · ${option.start}–${option.end}';

  void _snack(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _openSlot(FreeSlot slot) async {
    final locale = Localizations.localeOf(context).toString();
    final starts = meetingStarts(slot, _resultDurationMin, widget.now());
    if (starts.isEmpty) {
      // The window ran out while the list was on screen.
      setState(() => _slots = upcomingSlots(
            _result?.slots ?? const [],
            _resultDurationMin,
            widget.now(),
          ));
      return;
    }
    final result = await showAppSheetCustom<_SlotChoice>(
      context,
      builder: (_) => _SlotSheet(
        slot: slot,
        dayLabel: _dayLabel(locale, slot.date),
        starts: starts,
        durationMin: _resultDurationMin,
        picked: _picked,
        tasked: _tasked,
        pollFull: _picked.length >= kMaxSlotsInPoll,
      ),
    );
    if (result == null || !mounted) return;
    final option = result.option;
    if (result.taskTitle != null) {
      await _createTask(option, result.taskTitle!);
    } else {
      setState(() {
        if (!_picked.remove(option) && _picked.length < kMaxSlotsInPoll) {
          _picked.add(option);
        }
      });
    }
  }

  Future<void> _createTask(MeetingOption option, String title) async {
    final l10n = context.l10n;
    if (_tasked.contains(option)) return;
    final now = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    await TaskDao(widget.db).insertTask(TasksCompanion.insert(
      id: const Uuid().v4(),
      userId: widget.userId,
      groupId: Value(widget.groupId),
      title: title,
      dueDate: Value(BigInt.from(option.startsAt.millisecondsSinceEpoch)),
      isGroup: const Value(true),
      updatedAt: now,
      syncStatus: const Value('pending_create'),
    ));
    if (!mounted) return;
    setState(() => _tasked.add(option));
    _snack(l10n.freeTime_taskCreated);
  }

  Future<void> _toPoll() async {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final navigator = Navigator.of(context);
    final options = [..._picked]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.startMin.compareTo(b.startMin);
      });
    final created = await showPollFormSheet(
      context,
      PollsRepository(widget.apiClient),
      initialQuestion: l10n.freeTime_pollQuestion,
      initialOptions: [for (final o in options) _optionTitle(locale, o)],
    );
    if (created != null && mounted) {
      setState(_picked.clear);
      _snack(
        l10n.freeTime_pollCreated,
        action: SnackBarAction(
          label: l10n.freeTime_openPolls,
          onPressed: () => navigator.push(MaterialPageRoute<void>(
            builder: (_) => PollsScreen(
              apiClient: widget.apiClient,
              userId: widget.userId,
            ),
          )),
        ),
      );
    }
  }

  /// What the user already did with times of [slot], for its subtitle.
  String? _slotMarks(FreeSlot slot) {
    final l10n = context.l10n;
    final inPoll = [
      for (final o in _picked)
        if (o.date == slot.date) o,
    ]..sort((a, b) => a.startMin.compareTo(b.startMin));
    final tasks = [
      for (final o in _tasked)
        if (o.date == slot.date) o,
    ]..sort((a, b) => a.startMin.compareTo(b.startMin));
    final marks = [
      if (inPoll.isNotEmpty)
        l10n.freeTime_markInPoll(inPoll.map((o) => o.start).join(', ')),
      if (tasks.isNotEmpty)
        l10n.freeTime_markTask(tasks.map((o) => o.start).join(', ')),
    ];
    return marks.isEmpty ? null : marks.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final locale = Localizations.localeOf(context).toString();
    final tooFew =
        widget.members.length < CoordinationRepository.minFreeTimeMembers;
    final result = _result;
    final slots = _slots;
    final canPoll = _picked.length >= kMinSlotsInPoll;

    return Scaffold(
      appBar: ContentAppBar(title: Text(l10n.freeTime_title)),
      bottomNavigationBar: _picked.isEmpty
          ? null
          : SafeArea(
              child: ContentColumn(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: canPoll ? _toPoll : null,
                  child: Text(l10n.freeTime_toPoll(_picked.length)),
                ),
              ),
            ),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: contentPadding(constraints.maxWidth, top: 8, bottom: 32),
          children: [
            Text(
              tooFew ? l10n.freeTime_tooFew : l10n.freeTime_intro,
              style: context.text.bodyMedium!.copyWith(color: p.textSecondary),
            ),
            if (!tooFew) ...[
              SectionHeader(l10n.freeTime_membersLabel),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in widget.members)
                    AppFilterChip(
                      key: ValueKey('free_member_${m.id}'),
                      label: m.name,
                      checkmark: true,
                      selected: _memberIds.contains(m.id),
                      // The server requires the caller among the people.
                      onTap: () {
                        if (m.id == widget.userId) return;
                        setState(() {
                          _memberIds.contains(m.id)
                              ? _memberIds.remove(m.id)
                              : _memberIds.add(m.id);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _enoughMembers
                    ? l10n.freeTime_membersHint
                    : l10n.freeTime_minMembers,
                style: context.text.bodySmall!.copyWith(
                  color: _enoughMembers ? p.textSecondary : p.danger,
                ),
              ),
              SectionHeader(l10n.freeTime_weekLabel),
              SegmentedToggle<int>(
                expand: true,
                segments: [
                  (0, l10n.freeTime_thisWeek),
                  (1, l10n.freeTime_nextWeek),
                ],
                value: _week,
                onChanged: (week) => setState(() => _week = week),
              ),
              SectionHeader(l10n.freeTime_durationLabel),
              FilterChipsRow<int>(
                horizontalPadding: 0,
                items: [
                  for (final min in const [60, 90, 120, 180])
                    (min, l10n.freeTime_durationMin(min)),
                ],
                value: _durationMin,
                onChanged: (min) => setState(() => _durationMin = min),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('free_time_find'),
                onPressed: _busy || !_enoughMembers ? null : _find,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.freeTime_find),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error == CoordinationFailure.offline
                      ? l10n.freeTime_errorOffline
                      : l10n.freeTime_errorGeneric,
                  style: context.text.bodySmall!.copyWith(color: p.danger),
                ),
              ],
              if (result != null) ...[
                const SizedBox(height: 16),
                if (result.withoutSchedule.isNotEmpty) ...[
                  Text(
                    l10n.freeTime_withoutSchedule(
                      result.withoutSchedule.map((m) => m.name).join(', '),
                    ),
                    style: context.text.bodySmall!.copyWith(color: p.warning),
                  ),
                  const SizedBox(height: 8),
                ],
                if (result.tooFewSchedules)
                  Text(
                    l10n.freeTime_tooFewSchedules,
                    style: context.text.bodyMedium,
                  )
                else if (slots.isEmpty)
                  Text(l10n.freeTime_noSlots, style: context.text.bodyMedium)
                else ...[
                  Text(
                    slots.first.everyoneFree
                        ? l10n.freeTime_selectHint
                        : '${l10n.freeTime_partialNotice} ${l10n.freeTime_selectHint}',
                    style: context.text.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  ListGroup(
                    children: [
                      for (var i = 0; i < slots.length; i++)
                        ListRow(
                          key: ValueKey('free_slot_$i'),
                          title: _slotTitle(locale, slots[i]),
                          subtitle: [
                            slots[i].everyoneFree
                                ? l10n.freeTime_allFree(slots[i].total)
                                : l10n.freeTime_partFree(
                                    slots[i].freeCount,
                                    slots[i].total,
                                  ),
                            ?_slotMarks(slots[i]),
                          ].join(' · '),
                          trailing: const ListRowChevron(),
                          onTap: () => _openSlot(slots[i]),
                        ),
                    ],
                  ),
                  if (_picked.isNotEmpty) ...[
                    SectionHeader(l10n.freeTime_pollOptions),
                    ListGroup(
                      children: [
                        for (final option in _picked)
                          ListRow(
                            key: ValueKey(
                              'free_option_${option.date}_${option.startMin}',
                            ),
                            title: _optionTitle(locale, option),
                            trailing: IconButton(
                              tooltip: l10n.freeTime_removeOption,
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () =>
                                  setState(() => _picked.remove(option)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// What the user decided in [_SlotSheet]: a meeting time to add to (or take
/// out of) the poll, or — with [taskTitle] — a group task to publish.
class _SlotChoice {
  final MeetingOption option;
  final String? taskTitle;

  const _SlotChoice(this.option, {this.taskTitle});
}

/// One free window: the user picks when the meeting starts and what to do
/// with that time. Publishing a task to the whole group is a separate,
/// labelled step with its own title field.
class _SlotSheet extends StatefulWidget {
  final FreeSlot slot;
  final String dayLabel;
  final List<int> starts;
  final int durationMin;
  final List<MeetingOption> picked;
  final Set<MeetingOption> tasked;
  final bool pollFull;

  const _SlotSheet({
    required this.slot,
    required this.dayLabel,
    required this.starts,
    required this.durationMin,
    required this.picked,
    required this.tasked,
    required this.pollFull,
  });

  @override
  State<_SlotSheet> createState() => _SlotSheetState();
}

class _SlotSheetState extends State<_SlotSheet> {
  late int _start = widget.starts.first;
  bool _taskStep = false;
  TextEditingController? _title;

  MeetingOption get _option => MeetingOption(
        date: widget.slot.date,
        startMin: _start,
        endMin: _start + widget.durationMin,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _title ??= TextEditingController(text: context.l10n.freeTime_taskTitle);
  }

  @override
  void dispose() {
    _title?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final option = _option;
    final inPoll = widget.picked.contains(option);
    final hasTask = widget.tasked.contains(option);
    final when = '${widget.dayLabel}, ${option.start}';

    final Widget primary;
    if (_taskStep) {
      primary = FilledButton(
        key: const ValueKey('free_task_publish'),
        onPressed: _title!.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(
                  _SlotChoice(option, taskTitle: _title!.text.trim()),
                ),
        child: Text(l10n.freeTime_taskPublish),
      );
    } else {
      primary = FilledButton(
        key: const ValueKey('free_slot_to_poll'),
        onPressed: !inPoll && widget.pollFull
            ? null
            : () => Navigator.of(context).pop(_SlotChoice(option)),
        child: Text(
          inPoll ? l10n.freeTime_removeFromPoll : l10n.freeTime_addToPoll,
        ),
      );
    }

    return AppSheetLayout(
      title: _taskStep ? l10n.freeTime_createTask : widget.dayLabel,
      primaryAction: primary,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _taskStep
            ? [
                AppTextField(
                  key: const ValueKey('free_task_title'),
                  controller: _title,
                  label: l10n.freeTime_taskTitleLabel,
                  autofocus: true,
                  inputFormatters: [LengthLimitingTextInputFormatter(255)],
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.freeTime_taskNotice(when),
                  style:
                      context.text.bodySmall!.copyWith(color: p.textSecondary),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => setState(() => _taskStep = false),
                    child: Text(l10n.freeTime_backToTime),
                  ),
                ),
              ]
            : [
                Text(
                  l10n.freeTime_windowLine(
                    '${widget.slot.start}–${widget.slot.end}',
                  ),
                  style:
                      context.text.bodySmall!.copyWith(color: p.textSecondary),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.freeTime_startLabel(widget.durationMin),
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final start in widget.starts)
                      AppFilterChip(
                        key: ValueKey('free_start_$start'),
                        label: formatMinutes(start),
                        selected: start == _start,
                        onTap: () => setState(() => _start = start),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.freeTime_meetingLine('${option.start}–${option.end}'),
                  key: const ValueKey('free_meeting_line'),
                  style: context.text.bodyLarge,
                ),
                if (!inPoll && widget.pollFull) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.freeTime_pollFull(kMaxSlotsInPoll),
                    style: context.text.bodySmall!.copyWith(color: p.warning),
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: hasTask
                      ? Text(
                          l10n.freeTime_taskExists,
                          style: context.text.bodySmall,
                        )
                      : OutlinedButton.icon(
                          key: const ValueKey('free_slot_task'),
                          onPressed: () => setState(() => _taskStep = true),
                          icon: const Icon(Icons.add_task_outlined, size: 18),
                          label: Text(l10n.freeTime_createTask),
                        ),
                ),
              ],
      ),
    );
  }
}
