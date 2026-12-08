import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/features/group/data/coordination_repository.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:uuid/uuid.dart';

const int kMinTeamSize = 2;
const int kMaxTeamSize = 10;

/// How many other seeds «Shuffle» tries before admitting that the line-up
/// stays the same (a small group has very few different splits).
const int kShuffleAttempts = 4;

/// Order-independent fingerprint of a line-up: the same people in the same
/// teams give the same string, whatever the order of teams and members.
String lineupSignature(List<SuggestedTeam> teams) {
  final parts = [
    for (final team in teams)
      ([for (final m in team.members) m.id]..sort()).join(','),
  ]..sort();
  return parts.join('|');
}

/// Splits the group into project teams. The server suggests a line-up from
/// members' skills and shared free time; nothing is saved until the user
/// confirms turning the teams into projects.
class TeamsScreen extends StatefulWidget {
  final AppDatabase db;
  final ApiClient apiClient;
  final String userId;
  final String groupId;
  final List<GroupMember> members;

  const TeamsScreen({
    super.key,
    required this.db,
    required this.apiClient,
    required this.userId,
    required this.groupId,
    required this.members,
  });

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  late final CoordinationRepository _repo =
      CoordinationRepository(widget.apiClient);
  int _teamSize = 3;
  bool _busy = false;
  CoordinationFailure? _error;
  TeamSuggestion? _suggestion;

  /// The size the shown line-up was asked for.
  int? _suggestedSize;

  void _setSize(int size) => setState(() {
        _teamSize = size;
        // The line-up on screen was built for another size.
        _suggestion = null;
        _suggestedSize = null;
        _error = null;
      });

  Future<void> _suggest({bool shuffle = false}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final previous = shuffle ? _suggestion : null;
      TeamSuggestion? result;
      if (previous == null) {
        result = await _repo.suggestTeams(teamSize: _teamSize);
      } else {
        // Another seed gives another line-up of the same quality, but in a
        // small group it is often the same one: try a few seeds.
        final before = lineupSignature(previous.teams);
        var seed = previous.seed;
        for (var i = 0; i < kShuffleAttempts; i++) {
          seed = (seed + 1) % 2147483647;
          result = await _repo.suggestTeams(teamSize: _teamSize, seed: seed);
          if (lineupSignature(result.teams) != before) break;
        }
        if (result != null && lineupSignature(result.teams) == before) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(l10n.teams_shuffleSame)));
        }
      }
      if (mounted) {
        setState(() {
          _suggestion = result;
          _suggestedSize = _teamSize;
        });
      }
    } on CoordinationException catch (e) {
      if (mounted) setState(() => _error = e.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Projects are shared with the whole group at once, so the user first
  /// sees what will be created and may rename it.
  Future<void> _createProjects() async {
    if (_busy) return;
    final teams = _suggestion?.teams ?? const <SuggestedTeam>[];
    if (teams.isEmpty) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final dao = ProjectDao(widget.db);
    try {
      final existing =
          await dao.watchProjects(widget.userId, widget.groupId).first;
      if (!mounted) return;
      final titles = await showAppSheetCustom<List<String>>(
        context,
        builder: (_) => _TeamProjectsSheet(
          teams: teams,
          takenTitles: {for (final p in existing) p.title.trim().toLowerCase()},
        ),
      );
      if (titles == null) return;
      for (var i = 0; i < teams.length; i++) {
        await dao.saveProject(
          id: const Uuid().v4(),
          userId: widget.userId,
          groupId: widget.groupId,
          title: titles[i],
          memberIds: [for (final m in teams[i].members) m.id],
        );
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.teams_projectsCreated(teams.length))),
        );
      navigator.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final tooFew = widget.members.length < 3;
    final teams = _suggestion?.teams ?? const <SuggestedTeam>[];
    final uneven = _suggestedSize != null &&
        teams.any((t) => t.members.length != _suggestedSize);
    final stepperStyle = IconButton.styleFrom(
      minimumSize: const Size(36, 36),
      fixedSize: const Size(36, 36),
      padding: EdgeInsets.zero,
      side: BorderSide(color: p.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    );

    return Scaffold(
      appBar: ContentAppBar(title: Text(l10n.teams_title)),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: contentPadding(constraints.maxWidth, top: 8, bottom: 32),
          children: [
            Text(
              tooFew ? l10n.teams_tooFew : l10n.teams_intro,
              style: context.text.bodyMedium!.copyWith(color: p.textSecondary),
            ),
            if (!tooFew) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.teams_sizeLabel,
                      style: context.text.bodyLarge,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('team_size_minus'),
                    tooltip: l10n.teams_sizeDecrease,
                    style: stepperStyle,
                    iconSize: 18,
                    icon: const Icon(Icons.remove),
                    onPressed: _teamSize > kMinTeamSize && !_busy
                        ? () => _setSize(_teamSize - 1)
                        : null,
                  ),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '$_teamSize',
                      key: const ValueKey('team_size_value'),
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('team_size_plus'),
                    tooltip: l10n.teams_sizeIncrease,
                    style: stepperStyle,
                    iconSize: 18,
                    icon: const Icon(Icons.add),
                    onPressed: _teamSize < kMaxTeamSize && !_busy
                        ? () => _setSize(_teamSize + 1)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('teams_suggest'),
                onPressed: _busy ? null : _suggest,
                child: _busy && _suggestion == null
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.teams_suggest),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  switch (_error!) {
                    CoordinationFailure.offline => l10n.teams_errorOffline,
                    CoordinationFailure.invalid => l10n.teams_errorInvalid,
                    CoordinationFailure.generic => l10n.teams_errorGeneric,
                  },
                  style: context.text.bodySmall!.copyWith(color: p.danger),
                ),
              ],
              if (uneven) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.teams_sizeUneven(
                    _suggestedSize!,
                    teams.map((t) => t.members.length).join(' + '),
                  ),
                  key: const ValueKey('teams_uneven_note'),
                  style: context.text.bodySmall,
                ),
              ],
              for (var i = 0; i < teams.length; i++) ...[
                SectionHeader(l10n.teams_teamName(i + 1)),
                if (teams[i].sharedFreeHours != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      l10n.teams_sharedHours(teams[i].sharedFreeHours!),
                      style: context.text.bodySmall,
                    ),
                  ),
                ListGroup(
                  children: [
                    for (final member in teams[i].members)
                      ListRow(
                        key: ValueKey('team_${i}_${member.id}'),
                        title: member.name,
                        subtitle: member.skills.isEmpty
                            ? l10n.teams_noSkills
                            : member.skills.join(', '),
                      ),
                  ],
                ),
              ],
              if (teams.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _busy ? null : () => _suggest(shuffle: true),
                        child: Text(
                          l10n.teams_shuffle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : _createProjects,
                        child: Text(
                          l10n.teams_createProjects,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Confirmation before teams become projects: lists what will be created,
/// lets the user name each project and says who will be able to edit it.
/// Pops the list of titles (one per team) when confirmed.
class _TeamProjectsSheet extends StatefulWidget {
  final List<SuggestedTeam> teams;

  /// Lower-cased titles of the group's existing projects.
  final Set<String> takenTitles;

  const _TeamProjectsSheet({required this.teams, required this.takenTitles});

  @override
  State<_TeamProjectsSheet> createState() => _TeamProjectsSheetState();
}

class _TeamProjectsSheetState extends State<_TeamProjectsSheet> {
  List<TextEditingController>? _titles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _titles ??= [
      for (var i = 0; i < widget.teams.length; i++)
        TextEditingController(text: context.l10n.teams_teamName(i + 1)),
    ];
  }

  @override
  void dispose() {
    for (final c in _titles ?? const <TextEditingController>[]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _valid => _titles!.every((c) => c.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final titles = _titles!;
    return AppSheetLayout(
      title: l10n.teams_confirmTitle,
      primaryAction: FilledButton(
        key: const ValueKey('teams_confirm_create'),
        onPressed: _valid
            ? () => Navigator.of(context)
                .pop([for (final c in titles) c.text.trim()])
            : null,
        child: Text(l10n.teams_confirmCreate(widget.teams.length)),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.teams_confirmMessage,
            style: context.text.bodySmall!.copyWith(color: p.textSecondary),
          ),
          for (var i = 0; i < widget.teams.length; i++) ...[
            const SizedBox(height: 16),
            AppTextField(
              key: ValueKey('team_project_title_$i'),
              controller: titles[i],
              label: l10n.teams_projectNameLabel(i + 1),
              inputFormatters: [LengthLimitingTextInputFormatter(160)],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 4),
            Text(
              widget.teams[i].members.map((m) => m.name).join(', '),
              style: context.text.bodySmall,
            ),
            if (widget.takenTitles
                .contains(titles[i].text.trim().toLowerCase()))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  l10n.teams_nameTaken,
                  style: context.text.bodySmall!.copyWith(color: p.warning),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
