import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:studyplan/core/database/app_database.dart';

/// Statuses of a board card, in column order.
const kCardStatuses = <String>['todo', 'in_progress', 'review', 'done'];

/// A card together with the project it belongs to.
typedef AssignedCard = ({ProjectCard card, Project project});

/// Local access to group projects and their board cards.
///
/// Every write stamps `updatedAt = now` and a pending `syncStatus`, so the
/// change is pushed on the next `POST /api/sync` (same convention as TaskDao).
/// The server decides who may write (project members); a refused edit is
/// replaced by the server copy during sync.
class ProjectDao {
  final AppDatabase db;
  ProjectDao(this.db);

  BigInt _now() => BigInt.from(DateTime.now().millisecondsSinceEpoch);

  /// User ids stored in [Project.memberIdsJson]; empty when unreadable.
  static List<String> memberIdsOf(Project project) {
    try {
      final decoded = jsonDecode(project.memberIdsJson);
      if (decoded is List) return decoded.whereType<String>().toList();
    } catch (_) {}
    return const [];
  }

  /// `pending_create` for a row the server has not seen yet, otherwise
  /// `pending_update`.
  static String _statusAfterEdit(String? current) =>
      current == null || current == 'pending_create'
          ? 'pending_create'
          : 'pending_update';

  /// Live projects of [groupId] stored for the account [userId].
  Stream<List<Project>> watchProjects(String userId, String groupId) {
    return (db.select(db.projects)
          ..where((t) =>
              t.userId.equals(userId) &
              t.groupId.equals(groupId) &
              t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.title), (t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Stream<Project?> watchProject(String id) {
    return (db.select(db.projects)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .watchSingleOrNull();
  }

  /// Live cards of a live project, in board order.
  Stream<List<ProjectCard>> watchCards(String projectId) {
    final query = db.select(db.projectCards).join([
      innerJoin(db.projects, db.projects.id.equalsExp(db.projectCards.projectId)),
    ])
      ..where(db.projectCards.projectId.equals(projectId) &
          db.projectCards.isDeleted.equals(false) &
          db.projects.isDeleted.equals(false))
      ..orderBy([
        OrderingTerm.asc(db.projectCards.position),
        OrderingTerm.asc(db.projectCards.updatedAt),
        OrderingTerm.asc(db.projectCards.id),
      ]);
    return query.watch().map(
          (rows) => rows.map((r) => r.readTable(db.projectCards)).toList(),
        );
  }

  /// Live cards of every live project of [groupId] (for progress in lists).
  Stream<List<ProjectCard>> watchGroupCards(String userId, String groupId) {
    final query = db.select(db.projectCards).join([
      innerJoin(db.projects, db.projects.id.equalsExp(db.projectCards.projectId)),
    ])
      ..where(db.projects.userId.equals(userId) &
          db.projects.groupId.equals(groupId) &
          db.projects.isDeleted.equals(false) &
          db.projectCards.isDeleted.equals(false));
    return query.watch().map(
          (rows) => rows.map((r) => r.readTable(db.projectCards)).toList(),
        );
  }

  /// Live cards assigned to [userId] in the live projects of [groupId].
  Stream<List<AssignedCard>> watchAssignedCards(String userId, String groupId) {
    final query = db.select(db.projectCards).join([
      innerJoin(db.projects, db.projects.id.equalsExp(db.projectCards.projectId)),
    ])
      ..where(db.projectCards.assigneeId.equals(userId) &
          db.projectCards.isDeleted.equals(false) &
          db.projects.isDeleted.equals(false) &
          db.projects.groupId.equals(groupId))
      ..orderBy([
        OrderingTerm.asc(db.projectCards.dueDate),
        OrderingTerm.asc(db.projectCards.id),
      ]);
    return query.watch().map((rows) => rows
        .map((r) => (
              card: r.readTable(db.projectCards),
              project: r.readTable(db.projects),
            ))
        .toList());
  }

  /// Creates the project [id] or replaces its editable fields.
  Future<void> saveProject({
    required String id,
    required String userId,
    required String groupId,
    required String title,
    required List<String> memberIds,
    String? description,
    DateTime? dueDate,
  }) {
    return db.transaction(() async {
      final existing = await (db.select(db.projects)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      await db.into(db.projects).insertOnConflictUpdate(ProjectsCompanion(
            id: Value(id),
            userId: Value(userId),
            groupId: Value(groupId),
            title: Value(title),
            description: Value(description),
            dueDate: Value(dueDate == null
                ? null
                : BigInt.from(dueDate.millisecondsSinceEpoch)),
            memberIdsJson: Value(jsonEncode(memberIds)),
            // A new project is created by this account; an edit keeps the creator.
            creatorId: Value(existing == null ? userId : existing.creatorId),
            isDeleted: const Value(false),
            updatedAt: Value(_now()),
            syncStatus: Value(_statusAfterEdit(existing?.syncStatus)),
          ));
      // People taken off the project lose their cards. The server does the
      // same and is the source of truth, so the cards are not marked pending.
      if (existing != null) {
        final removed = memberIdsOf(existing)
            .where((m) => !memberIds.contains(m))
            .toList();
        if (removed.isNotEmpty) {
          await (db.update(db.projectCards)
                ..where((t) =>
                    t.projectId.equals(id) & t.assigneeId.isIn(removed)))
              .write(const ProjectCardsCompanion(assigneeId: Value(null)));
        }
      }
    });
  }

  /// Creates the card [id] or replaces its editable fields. `completedAt` is
  /// set when the card becomes done and kept while it stays done.
  Future<void> saveCard({
    required String id,
    required String userId,
    required String projectId,
    required String title,
    String? description,
    String status = 'todo',
    String? assigneeId,
    DateTime? dueDate,
    int? position,
  }) {
    return db.transaction(() async {
      final existing = await (db.select(db.projectCards)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      final now = _now();
      final completedAt =
          status == 'done' ? (existing?.completedAt ?? now) : null;
      await db.into(db.projectCards).insertOnConflictUpdate(ProjectCardsCompanion(
            id: Value(id),
            userId: Value(userId),
            projectId: Value(projectId),
            title: Value(title),
            description: Value(description),
            status: Value(status),
            assigneeId: Value(assigneeId),
            dueDate: Value(dueDate == null
                ? null
                : BigInt.from(dueDate.millisecondsSinceEpoch)),
            position: Value(position ?? existing?.position ?? 0),
            completedAt: Value(completedAt),
            isDeleted: const Value(false),
            updatedAt: Value(now),
            syncStatus: Value(_statusAfterEdit(existing?.syncStatus)),
          ));
    });
  }

  /// Moves a card to another column.
  Future<void> moveCard(String id, String status) {
    return db.transaction(() async {
      final existing = await (db.select(db.projectCards)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing == null || existing.status == status) return;
      final now = _now();
      await (db.update(db.projectCards)..where((t) => t.id.equals(id))).write(
        ProjectCardsCompanion(
          status: Value(status),
          completedAt: Value(status == 'done' ? now : null),
          updatedAt: Value(now),
          syncStatus: Value(_statusAfterEdit(existing.syncStatus)),
        ),
      );
    });
  }

  Future<void> softDeleteProject(String id) {
    return (db.update(db.projects)..where((t) => t.id.equals(id))).write(
      ProjectsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(_now()),
        syncStatus: const Value('pending_delete'),
      ),
    );
  }

  Future<void> softDeleteCard(String id) {
    return (db.update(db.projectCards)..where((t) => t.id.equals(id))).write(
      ProjectCardsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(_now()),
        syncStatus: const Value('pending_delete'),
      ),
    );
  }

  /// Removes every project and card from the device (after a group change).
  Future<void> purgeAll() {
    return db.transaction(() async {
      await db.delete(db.projectCards).go();
      await db.delete(db.projects).go();
    });
  }
}
