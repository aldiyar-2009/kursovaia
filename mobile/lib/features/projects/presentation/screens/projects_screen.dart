import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/projects/domain/project_stats.dart';
import 'package:studyplan/features/projects/presentation/screens/project_board_screen.dart';
import 'package:studyplan/features/projects/presentation/widgets/project_form_sheet.dart';

/// How many of the user's own cards are listed above the projects.
const int kMyCardsLimit = 5;

/// Projects of the user's group and the cards assigned to the user.
class ProjectsScreen extends StatefulWidget {
  final AppDatabase db;
  final String userId;
  final String groupId;
  final List<GroupMember> members;

  const ProjectsScreen({
    super.key,
    required this.db,
    required this.userId,
    required this.groupId,
    required this.members,
  });

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  late final ProjectDao _dao = ProjectDao(widget.db);
  late final Stream<List<Project>> _projects =
      _dao.watchProjects(widget.userId, widget.groupId);
  late final Stream<List<ProjectCard>> _cards =
      _dao.watchGroupCards(widget.userId, widget.groupId);
  late final Stream<List<AssignedCard>> _mine =
      _dao.watchAssignedCards(widget.userId, widget.groupId);

  void _openBoard(String projectId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectBoardScreen(
          db: widget.db,
          userId: widget.userId,
          projectId: projectId,
          members: widget.members,
        ),
      ),
    );
  }

  Future<void> _create() async {
    final id = await showProjectFormSheet(
      context,
      db: widget.db,
      userId: widget.userId,
      groupId: widget.groupId,
      members: widget.members,
    );
    if (id != null && mounted) _openBoard(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    return Scaffold(
      appBar: ContentAppBar(
        title: Text(l10n.projects_title),
        actions: [
          IconButton(
            tooltip: l10n.projects_create,
            icon: const Icon(Icons.add),
            onPressed: _create,
          ),
        ],
      ),
      body: StreamBuilder<List<Project>>(
        stream: _projects,
        builder: (context, projectsSnapshot) {
          final projects = projectsSnapshot.data;
          if (projects == null) {
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          if (projects.isEmpty) {
            return EmptyState(
              title: l10n.projects_emptyTitle,
              message: l10n.projects_emptyMessage,
              actionLabel: l10n.projects_create,
              onAction: _create,
            );
          }
          return StreamBuilder<List<ProjectCard>>(
            stream: _cards,
            builder: (context, cardsSnapshot) {
              final cards = cardsSnapshot.data ?? const <ProjectCard>[];
              return StreamBuilder<List<AssignedCard>>(
                stream: _mine,
                builder: (context, mineSnapshot) {
                  final mine = (mineSnapshot.data ?? const <AssignedCard>[])
                      .where((a) => a.card.status != 'done')
                      .take(kMyCardsLimit)
                      .toList();
                  return LayoutBuilder(
                    builder: (context, constraints) => ListView(
                      padding: contentPadding(
                        constraints.maxWidth,
                        top: 4,
                        bottom: 32,
                      ),
                      children: [
                        if (mine.isNotEmpty) ...[
                          SectionHeader(l10n.projects_myCards),
                          ListGroup(
                            children: [
                              for (final a in mine)
                                ListRow(
                                  key: ValueKey('my_card_${a.card.id}'),
                                  title: a.card.title,
                                  subtitle: [
                                    a.project.title,
                                    if (a.card.dueDate != null)
                                      l10n.projects_dueUntil(
                                        DateFormat.MMMd(locale).format(
                                          DateTime.fromMillisecondsSinceEpoch(
                                            a.card.dueDate!.toInt(),
                                          ),
                                        ),
                                      ),
                                  ].join(' · '),
                                  titleColor:
                                      isCardOverdue(a.card, DateTime.now())
                                          ? context.palette.danger
                                          : null,
                                  trailing: const ListRowChevron(),
                                  onTap: () => _openBoard(a.project.id),
                                ),
                            ],
                          ),
                          SectionHeader(l10n.projects_all),
                        ],
                        ListGroup(
                          children: [
                            for (final project in projects)
                              _projectRow(project, cards),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _projectRow(Project project, List<ProjectCard> cards) {
    final l10n = context.l10n;
    final progress =
        projectProgress(cards.where((c) => c.projectId == project.id));
    return ListRow(
      key: ValueKey('project_${project.id}'),
      title: project.title,
      subtitle: [
        l10n.group_membersCount(ProjectDao.memberIdsOf(project).length),
        progress.total == 0
            ? l10n.projects_noCards
            : l10n.projects_progress(progress.done, progress.total),
      ].join(' · '),
      trailing: const ListRowChevron(),
      onTap: () => _openBoard(project.id),
    );
  }
}
