import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';

void main() {
  late AppDatabase db;
  late ProjectDao dao;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dao = ProjectDao(db);
  });

  tearDown(() => db.close());

  Future<Project> project(String id) =>
      (db.select(db.projects)..where((t) => t.id.equals(id))).getSingle();
  Future<ProjectCard> card(String id) =>
      (db.select(db.projectCards)..where((t) => t.id.equals(id))).getSingle();

  Future<void> markSynced() async {
    await db.update(db.projects).write(const ProjectsCompanion(syncStatus: Value('synced')));
    await db.update(db.projectCards).write(const ProjectCardsCompanion(syncStatus: Value('synced')));
  }

  test('a new project is pending_create and lists its members', () async {
    await dao.saveProject(
      id: 'p1',
      userId: 'u1',
      groupId: 'g1',
      title: 'Coursework',
      memberIds: ['u1', 'u2'],
    );

    final row = await project('p1');
    expect(row.syncStatus, 'pending_create');
    expect(ProjectDao.memberIdsOf(row), ['u1', 'u2']);
    expect(row.updatedAt > BigInt.zero, isTrue);
  });

  test('editing a synced project makes it pending_update and keeps its cards', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'Old', memberIds: ['u1']);
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Card');
    await markSynced();

    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'New', memberIds: ['u1', 'u2']);

    final row = await project('p1');
    expect(row.title, 'New');
    expect(row.syncStatus, 'pending_update');
    expect((await card('k1')).syncStatus, 'synced');
  });

  test('the creator is stored on create and survives an edit by somebody else', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'A', memberIds: ['u2', 'u3']);
    expect((await project('p1')).creatorId, 'u1');

    await dao.saveProject(id: 'p1', userId: 'u2', groupId: 'g1', title: 'B', memberIds: ['u2', 'u3']);
    final edited = await project('p1');
    expect(edited.title, 'B');
    expect(edited.creatorId, 'u1');
  });

  test('a member taken off the project loses the cards assigned to them', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'A', memberIds: ['u1', 'u2']);
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Mine', assigneeId: 'u1');
    await dao.saveCard(id: 'k2', userId: 'u1', projectId: 'p1', title: 'Theirs', assigneeId: 'u2');
    await markSynced();

    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'A', memberIds: ['u2']);

    expect((await card('k1')).assigneeId, isNull);
    // The server does the same; the card itself is not a local edit.
    expect((await card('k1')).syncStatus, 'synced');
    expect((await card('k2')).assigneeId, 'u2');
  });

  test('moving a card to done stamps completedAt, moving it back clears it', () async {
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Card');
    await markSynced();

    await dao.moveCard('k1', 'done');
    var row = await card('k1');
    expect(row.status, 'done');
    expect(row.completedAt, isNotNull);
    expect(row.syncStatus, 'pending_update');

    await dao.moveCard('k1', 'review');
    row = await card('k1');
    expect(row.status, 'review');
    expect(row.completedAt, isNull);
  });

  test('saving a card as done from the sheet also stamps completedAt once', () async {
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Card', status: 'done');
    final first = (await card('k1')).completedAt;
    expect(first, isNotNull);

    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Renamed', status: 'done');
    expect((await card('k1')).completedAt, first);
  });

  test('watchers hide deleted rows and other groups', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'Mine', memberIds: ['u1']);
    await dao.saveProject(id: 'p2', userId: 'u1', groupId: 'g2', title: 'Other group', memberIds: ['u1']);
    await dao.saveProject(id: 'p3', userId: 'u1', groupId: 'g1', title: 'Deleted', memberIds: ['u1']);
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'B', position: 2);
    await dao.saveCard(id: 'k2', userId: 'u1', projectId: 'p1', title: 'A', position: 1);
    await dao.saveCard(id: 'k3', userId: 'u1', projectId: 'p1', title: 'Gone');
    await dao.saveCard(id: 'k4', userId: 'u1', projectId: 'p3', title: 'Of deleted project', assigneeId: 'u1');
    await dao.softDeleteProject('p3');
    await dao.softDeleteCard('k3');

    expect((await dao.watchProjects('u1', 'g1').first).map((p) => p.id), ['p1']);
    expect((await dao.watchCards('p1').first).map((c) => c.id), ['k2', 'k1']);
    expect((await project('p3')).syncStatus, 'pending_delete');
    // Cards of a deleted project disappear with it.
    expect(await dao.watchCards('p3').first, isEmpty);
  });

  test('watchAssignedCards returns live cards assigned to the user in live projects', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'Mine', memberIds: ['u1']);
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Mine', assigneeId: 'u1');
    await dao.saveCard(id: 'k2', userId: 'u1', projectId: 'p1', title: 'Theirs', assigneeId: 'u2');
    await dao.saveCard(id: 'k3', userId: 'u1', projectId: 'p1', title: 'Done', assigneeId: 'u1', status: 'done');

    final assigned = await dao.watchAssignedCards('u1', 'g1').first;
    expect(assigned.map((c) => c.card.id), ['k1', 'k3']);
    expect(assigned.first.project.title, 'Mine');
  });

  test('purgeAll removes every project and card, pending ones included', () async {
    await dao.saveProject(id: 'p1', userId: 'u1', groupId: 'g1', title: 'Mine', memberIds: ['u1']);
    await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'Card');

    await dao.purgeAll();

    expect(await db.select(db.projects).get(), isEmpty);
    expect(await db.select(db.projectCards).get(), isEmpty);
  });
}
