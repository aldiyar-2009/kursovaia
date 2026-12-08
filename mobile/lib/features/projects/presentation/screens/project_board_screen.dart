import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/confirm_dialog.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/segmented_toggle.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/projects/domain/project_stats.dart';
import 'package:studyplan/features/projects/presentation/widgets/card_sheet.dart';
import 'package:studyplan/features/projects/presentation/widgets/project_form_sheet.dart';

/// Width from which the four columns are shown side by side.
const double kBoardWideBreakpoint = 840;

enum _ProjectAction { edit, delete }

/// Kanban board of one project plus the «Contribution» tab.
///
/// Everything is read from drift and written through [ProjectDao], so the
/// board works offline; only project members may edit (the server enforces
/// it, the UI just hides the actions).
class ProjectBoardScreen extends StatefulWidget {
  final AppDatabase db;
  final String userId;
  final String projectId;

  /// Members of the user's group (id → name lookups, member picker).
  final List<GroupMember> members;

  /// Current time for overdue marks; `DateTime.now` by default.
  final DateTime Function() now;

  const ProjectBoardScreen({
    super.key,
    required this.db,
    required this.userId,
    required this.projectId,
    required this.members,
    this.now = DateTime.now,
  });

  @override
  State<ProjectBoardScreen> createState() => _ProjectBoardScreenState();
}

class _ProjectBoardScreenState extends State<ProjectBoardScreen> {
  late final ProjectDao _dao = ProjectDao(widget.db);
  late final Stream<Project?> _project = _dao.watchProject(widget.projectId);
  late final Stream<List<ProjectCard>> _cards =
      _dao.watchCards(widget.projectId);
  int _tab = 0;
  String _status = kCardStatuses.first;

  String _nameOf(String id) {
    for (final m in widget.members) {
      if (m.id == id) return m.name;
    }
    return context.l10n.projects_formerMember;
  }

  Future<void> _openCard(
    Project project,
    List<ProjectCard> cards, {
    ProjectCard? card,
    String? status,
    required bool canEdit,
  }) {
    return showCardSheet(
      context,
      db: widget.db,
      userId: widget.userId,
      projectId: project.id,
      assignees: {
        for (final id in ProjectDao.memberIdsOf(project)) id: _nameOf(id),
      },
      card: card,
      initialStatus: status ?? _status,
      position: cards.length,
      canEdit: canEdit,
    );
  }

  Future<void> _editProject(Project project) => showProjectFormSheet(
        context,
        db: widget.db,
        userId: widget.userId,
        groupId: project.groupId,
        members: widget.members,
        project: project,
      );

  Future<void> _deleteProject(Project project) async {
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.projects_deleteConfirmTitle,
      message: l10n.projects_deleteConfirmMessage,
      confirmLabel: l10n.common_delete,
      destructive: true,
    );
    if (!ok) return;
    await _dao.softDeleteProject(project.id);
    navigator.pop();
  }

  /// Moves a card to another column straight from the list and says where
  /// it went (the card leaves the column that is on screen).
  Future<void> _moveCard(ProjectCard card, String status) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    await _dao.moveCard(card.id, status);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l10n.projects_movedTo(cardStatusLabel(l10n, status))),
        action: SnackBarAction(
          label: l10n.projects_showColumn,
          onPressed: () {
            if (mounted) setState(() => _status = status);
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<Project?>(
      stream: _project,
      builder: (context, projectSnapshot) {
        final project = projectSnapshot.data;
        if (project == null) {
          return Scaffold(
            appBar: ContentAppBar(title: Text(l10n.projects_title)),
            body: projectSnapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : Center(
                    child: Text(
                      l10n.projects_notFound,
                      style: context.text.bodyMedium,
                    ),
                  ),
          );
        }
        final canEdit =
            ProjectDao.memberIdsOf(project).contains(widget.userId);
        return StreamBuilder<List<ProjectCard>>(
          stream: _cards,
          builder: (context, cardsSnapshot) {
            final cards = cardsSnapshot.data ?? const <ProjectCard>[];
            // The creator may take back a project nobody has worked on yet
            // (the server allows exactly this to a non-member).
            final canTakeBack = !canEdit &&
                project.creatorId == widget.userId &&
                cardsSnapshot.hasData &&
                cards.isEmpty;
            return Scaffold(
              appBar: ContentAppBar(
                maxWidth: double.infinity,
                title: Text(project.title),
                actions: [
                  if (canEdit) ...[
                    IconButton(
                      tooltip: l10n.projects_addCard,
                      icon: const Icon(Icons.add),
                      onPressed: () =>
                          _openCard(project, cards, canEdit: true),
                    ),
                    PopupMenuButton<_ProjectAction>(
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (action) => switch (action) {
                        _ProjectAction.edit => _editProject(project),
                        _ProjectAction.delete => _deleteProject(project),
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: _ProjectAction.edit,
                          child: Text(l10n.projects_edit),
                        ),
                        PopupMenuItem(
                          value: _ProjectAction.delete,
                          child: Text(
                            l10n.projects_delete,
                            style: TextStyle(color: context.palette.danger),
                          ),
                        ),
                      ],
                    ),
                  ] else if (canTakeBack)
                    PopupMenuButton<_ProjectAction>(
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (_) => _deleteProject(project),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: _ProjectAction.delete,
                          child: Text(
                            l10n.projects_delete,
                            style: TextStyle(color: context.palette.danger),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: kContentMaxWidth),
                        child: SegmentedToggle<int>(
                          key: const ValueKey('project_tabs'),
                          expand: true,
                          segments: [
                            (0, l10n.projects_tabBoard),
                            (1, l10n.projects_tabContribution),
                          ],
                          value: _tab,
                          onChanged: (tab) => setState(() => _tab = tab),
                        ),
                      ),
                    ),
                  ),
                  if (!canEdit)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Text(
                        canTakeBack
                            ? l10n.projects_readOnlyCreator
                            : l10n.projects_readOnly,
                        style: context.text.bodySmall,
                      ),
                    ),
                  Expanded(
                    child: _tab == 1
                        ? _ContributionView(
                            contributions: contributionOf(
                              cards,
                              ProjectDao.memberIdsOf(project),
                              widget.now(),
                            ),
                            nameOf: _nameOf,
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) =>
                                constraints.maxWidth >= kBoardWideBreakpoint
                                    ? _wideBoard(project, cards, canEdit)
                                    : _narrowBoard(project, cards, canEdit),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _cardTile(
    Project project,
    List<ProjectCard> cards,
    ProjectCard card,
    bool canEdit, {
    bool quickMove = false,
  }) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final assignee = card.assigneeId;
    final due = card.dueDate;
    final overdue = isCardOverdue(card, widget.now());
    return ListRow(
      key: ValueKey('card_${card.id}'),
      title: card.title,
      subtitle: [
        assignee == null ? l10n.projects_unassigned : _nameOf(assignee),
        if (due != null)
          l10n.projects_dueUntil(
            DateFormat.MMMd(locale).format(
              DateTime.fromMillisecondsSinceEpoch(due.toInt()),
            ),
          ),
      ].join(' · '),
      titleColor: overdue ? context.palette.danger : null,
      trailing: quickMove && canEdit
          ? PopupMenuButton<String>(
              key: ValueKey('card_move_${card.id}'),
              tooltip: l10n.projects_moveCard,
              icon: const Icon(Icons.drive_file_move_outlined, size: 20),
              onSelected: (status) => _moveCard(card, status),
              itemBuilder: (context) => [
                for (final status in kCardStatuses)
                  if (status != card.status)
                    PopupMenuItem(
                      value: status,
                      child: Text(cardStatusLabel(l10n, status)),
                    ),
              ],
            )
          : null,
      onTap: () => _openCard(project, cards, card: card, canEdit: canEdit),
    );
  }

  Widget _narrowBoard(Project project, List<ProjectCard> cards, bool canEdit) {
    final l10n = context.l10n;
    final column = cards.where((c) => c.status == _status).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        FilterChipsRow<String>(
          key: const ValueKey('board_columns'),
          horizontalPadding: 16,
          items: [
            for (final status in kCardStatuses)
              (
                status,
                l10n.projects_statusWithCount(
                  cardStatusLabel(l10n, status),
                  cards.where((c) => c.status == status).length,
                ),
              ),
          ],
          value: _status,
          onChanged: (status) => setState(() => _status = status),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: column.isEmpty
              ? EmptyState(
                  title: l10n.projects_columnEmpty,
                  message: cardStatusLabel(l10n, _status),
                  actionLabel: canEdit ? l10n.projects_addCard : null,
                  onAction: canEdit
                      ? () => _openCard(project, cards, canEdit: true)
                      : null,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    ListGroup(
                      children: [
                        for (final card in column)
                          _cardTile(
                            project,
                            cards,
                            card,
                            canEdit,
                            quickMove: true,
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _wideBoard(Project project, List<ProjectCard> cards, bool canEdit) {
    final l10n = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final status in kCardStatuses) ...[
            if (status != kCardStatuses.first) const SizedBox(width: 12),
            Expanded(
              child: DragTarget<String>(
                key: ValueKey('board_column_$status'),
                onWillAcceptWithDetails: (_) => canEdit,
                onAcceptWithDetails: (details) =>
                    _dao.moveCard(details.data, status),
                builder: (context, candidates, _) {
                  final column =
                      cards.where((c) => c.status == status).toList();
                  return Container(
                    decoration: BoxDecoration(
                      color: candidates.isEmpty ? p.surface : p.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.projects_statusWithCount(
                                    cardStatusLabel(l10n, status),
                                    column.length,
                                  ),
                                  style: context.text.labelLarge,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (canEdit)
                                IconButton(
                                  tooltip: l10n.projects_addCard,
                                  icon: const Icon(Icons.add, size: 18),
                                  onPressed: () => _openCard(
                                    project,
                                    cards,
                                    status: status,
                                    canEdit: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: p.border),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final card in column)
                                canEdit
                                    ? Draggable<String>(
                                        data: card.id,
                                        feedback: Material(
                                          color: p.surface,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.md,
                                            ),
                                            side: BorderSide(color: p.border),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Text(
                                              card.title,
                                              style: context.text.bodyMedium,
                                            ),
                                          ),
                                        ),
                                        child: _cardTile(
                                          project,
                                          cards,
                                          card,
                                          canEdit,
                                        ),
                                      )
                                    : _cardTile(project, cards, card, canEdit),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Who holds how many cards and how many of them are done.
class _ContributionView extends StatelessWidget {
  final List<MemberContribution> contributions;
  final String Function(String id) nameOf;

  const _ContributionView({required this.contributions, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: contentPadding(constraints.maxWidth, top: 8, bottom: 32),
        children: [
          for (final c in contributions)
            Padding(
              key: ValueKey('contribution_${c.memberId}'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(nameOf(c.memberId), style: context.text.bodyLarge),
                  const SizedBox(height: 2),
                  Text(
                    c.assigned == 0
                        ? l10n.projects_contributionEmpty
                        : [
                            l10n.projects_progress(c.done, c.assigned),
                            if (c.overdue > 0)
                              l10n.projects_overdue(c.overdue),
                          ].join(' · '),
                    style: context.text.bodySmall!.copyWith(
                      color: c.overdue > 0 ? p.danger : p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: c.share,
                      minHeight: 4,
                      backgroundColor: p.surfaceMuted,
                      color: p.success,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
