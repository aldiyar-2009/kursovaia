import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/projects/domain/project_stats.dart';
import 'package:studyplan/features/projects/presentation/screens/project_board_screen.dart';
import 'package:studyplan/features/projects/presentation/screens/projects_screen.dart';

import '../group/group_test_utils.dart';

const _members = [
  GroupMember(id: 'u1', name: 'Айгерим'),
  GroupMember(id: 'u2', name: 'Данияр'),
  GroupMember(id: 'u3', name: 'Тимур'),
];

final _now = DateTime(2026, 11, 26, 12);

ProjectCard _card(
  String id, {
  String status = 'todo',
  String? assignee,
  DateTime? due,
  bool deleted = false,
}) => ProjectCard(
  id: id,
  userId: 'u1',
  projectId: 'p1',
  title: id,
  status: status,
  assigneeId: assignee,
  dueDate: due == null ? null : BigInt.from(due.millisecondsSinceEpoch),
  position: 0,
  isDeleted: deleted,
  updatedAt: BigInt.one,
  syncStatus: 'synced',
);

Future<AppDatabase> _seed({List<String> memberIds = const ['u1', 'u2']}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final dao = ProjectDao(db);
  await dao.saveProject(
    id: 'p1',
    userId: 'u1',
    groupId: 'g1',
    title: 'Курсовой по БД',
    memberIds: memberIds,
  );
  await dao.saveCard(id: 'k1', userId: 'u1', projectId: 'p1', title: 'ER-диаграмма', assigneeId: 'u2', position: 0);
  await dao.saveCard(id: 'k2', userId: 'u1', projectId: 'p1', title: 'Скрипт миграций', position: 1);
  await dao.saveCard(id: 'k3', userId: 'u1', projectId: 'p1', title: 'Выбор темы', status: 'done', assigneeId: 'u1', position: 2);
  return db;
}

Widget _board(AppDatabase db, {String userId = 'u1'}) => wrapApp(
  ProjectBoardScreen(
    db: db,
    userId: userId,
    projectId: 'p1',
    members: _members,
    now: () => _now,
  ),
);

/// Lets drift answer (real async) between frames.
Future<void> _settleDb(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('project stats', () {
    test('progress ignores deleted cards', () {
      final progress = projectProgress([
        _card('a', status: 'done'),
        _card('b'),
        _card('c', status: 'done', deleted: true),
      ]);
      expect(progress, (done: 1, total: 2));
    });

    test('a card is overdue only while it is not done', () {
      final yesterday = _now.subtract(const Duration(days: 1));
      expect(isCardOverdue(_card('a', due: yesterday), _now), isTrue);
      expect(isCardOverdue(_card('a', due: yesterday, status: 'done'), _now), isFalse);
      expect(isCardOverdue(_card('a', due: _now.add(const Duration(days: 1))), _now), isFalse);
      expect(isCardOverdue(_card('a'), _now), isFalse);
    });

    test('contribution counts assigned, done and overdue per member', () {
      final yesterday = _now.subtract(const Duration(days: 1));
      final result = contributionOf(
        [
          _card('a', assignee: 'u1', status: 'done'),
          _card('b', assignee: 'u1', due: yesterday),
          _card('c', assignee: 'u2'),
          _card('d'),
          _card('e', assignee: 'u2', deleted: true),
          _card('f', assignee: 'gone', status: 'done'),
        ],
        ['u1', 'u2', 'u3'],
        _now,
      );

      expect(result.map((c) => c.memberId), ['u1', 'u2', 'u3', 'gone']);
      expect((result[0].assigned, result[0].done, result[0].overdue), (2, 1, 1));
      expect(result[0].share, 0.5);
      expect((result[1].assigned, result[1].done, result[1].overdue), (1, 0, 0));
      expect((result[2].assigned, result[2].share), (0, 0.0));
      expect(result[3].done, 1);
    });
  });

  group('ProjectBoardScreen', () {
    testWidgets('phone: one column at a time, switched by chips', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('board_columns')), findsOneWidget);
      expect(find.text('К выполнению · 2'), findsOneWidget);
      expect(find.text('ER-диаграмма'), findsOneWidget);
      expect(find.text('Данияр'), findsOneWidget);
      expect(find.text('Не назначен'), findsOneWidget);
      expect(find.text('Выбор темы'), findsNothing);

      // The chips scroll sideways on a phone; the last column is off screen.
      await tester.drag(find.byKey(const ValueKey('board_columns')), const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Готово · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Выбор темы'), findsOneWidget);
      expect(find.text('ER-диаграмма'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('wide screen: four columns side by side', (tester) async {
      usePhoneSize(tester, const Size(1100, 800));
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();

      expect(find.byType(FilterChipsRow<String>), findsNothing);
      for (final status in kCardStatuses) {
        expect(find.byKey(ValueKey('board_column_$status')), findsOneWidget);
      }
      expect(find.text('ER-диаграмма'), findsOneWidget);
      expect(find.text('Выбор темы'), findsOneWidget);
      expect(find.text('Проверка · 0'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('moving a card to done through its sheet stamps completedAt', (
      tester,
    ) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ER-диаграмма'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card_status')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Готово').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      final row = await tester.runAsync(
        () => (db.select(db.projectCards)..where((t) => t.id.equals('k1'))).getSingle(),
      );
      expect(row!.status, 'done');
      expect(row.completedAt, isNotNull);
      expect(row.assigneeId, 'u2');
      expect(find.text('К выполнению · 1'), findsOneWidget);
      expect(find.text('ER-диаграмма'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('phone: a card is moved from its row and the app says where it went', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card_move_k1')));
      await tester.pumpAndSettle();
      // The current column is not offered.
      expect(find.widgetWithText(PopupMenuItem<String>, 'К выполнению'), findsNothing);
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'В работе'));
      await _settleDb(tester);

      final row = await tester.runAsync(
        () => (db.select(db.projectCards)..where((t) => t.id.equals('k1'))).getSingle(),
      );
      expect(row!.status, 'in_progress');
      expect(row.syncStatus, 'pending_create');
      expect(find.text('Перенесено в «В работе»'), findsOneWidget);
      expect(find.text('К выполнению · 1'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('deleting a card asks first', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;
      Future<bool> deleted() async => (await tester.runAsync(
        () => (db.select(db.projectCards)..where((t) => t.id.equals('k1'))).getSingle(),
      ))!.isDeleted;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ER-диаграмма'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Удалить карточку'));
      await tester.tap(find.text('Удалить карточку'));
      await tester.pumpAndSettle();
      expect(find.text('Удалить карточку?'), findsOneWidget);
      expect(find.textContaining('исчезнет у всех участников группы'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await _settleDb(tester);
      expect(await deleted(), isFalse);

      await tester.tap(find.text('Удалить карточку'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
      await _settleDb(tester);
      expect(await deleted(), isTrue);

      await disposeWithDb(tester, db);
    });

    testWidgets('taking yourself off a project warns and asks before saving', (tester) async {
      usePhoneSize(tester, const Size(360, 1000));
      final db = await tester.runAsync(_seed) as AppDatabase;
      Future<List<String>> members() async => ProjectDao.memberIdsOf((await tester.runAsync(
        () => (db.select(db.projects)..where((t) => t.id.equals('p1'))).getSingle(),
      ))!);

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Изменить проект'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('project_leave_warning')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('project_member_u1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('project_leave_warning')), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();
      expect(find.text('Выйти из проекта?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await _settleDb(tester);
      // Cancelled: still a member, the form is still open.
      expect(await members(), ['u1', 'u2']);
      expect(find.widgetWithText(FilledButton, 'Сохранить'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
      await _settleDb(tester);
      expect(await members(), ['u2']);
      // The card that was assigned to the user is free again.
      final mine = await tester.runAsync(
        () => (db.select(db.projectCards)..where((t) => t.id.equals('k3'))).getSingle(),
      );
      expect(mine!.assigneeId, isNull);
      expect(find.textContaining('только для просмотра'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('the creator outside the team may delete a project without cards', (tester) async {
      usePhoneSize(tester);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => ProjectDao(db).saveProject(
        id: 'p1',
        userId: 'u1',
        groupId: 'g1',
        title: 'Команда 2',
        memberIds: ['u2', 'u3'],
      ));

      await tester.pumpWidget(wrapApp(Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => ProjectBoardScreen(db: db, userId: 'u1', projectId: 'p1', members: _members, now: () => _now),
        ),
      )));
      await _settleDb(tester);

      expect(find.textContaining('Вы создали этот проект'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(find.text('Изменить проект'), findsNothing);
      await tester.tap(find.text('Удалить проект'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
      await _settleDb(tester);

      final row = await tester.runAsync(() => db.select(db.projects).getSingle());
      expect(row!.isDeleted, isTrue);
      expect(row.syncStatus, 'pending_delete');

      await disposeWithDb(tester, db);
    });

    testWidgets('the creator outside the team cannot delete a project that has cards', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(() => _seed(memberIds: const ['u2', 'u3'])) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await _settleDb(tester);

      expect(find.textContaining('только для просмотра'), findsOneWidget);
      expect(find.byIcon(Icons.more_horiz), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('a group member outside the project gets a read-only board', (
      tester,
    ) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db, userId: 'u3'));
      await tester.pumpAndSettle();

      expect(find.textContaining('только для просмотра'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
      expect(find.byIcon(Icons.more_horiz), findsNothing);

      await tester.tap(find.text('ER-диаграмма'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Сохранить'), findsNothing);
      expect(find.text('Удалить карточку'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('the contribution tab shows what each member has done', (
      tester,
    ) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Вклад'));
      await tester.pumpAndSettle();

      expect(find.text('Айгерим'), findsOneWidget);
      expect(find.text('сделано 1 из 1'), findsOneWidget);
      expect(find.text('Данияр'), findsOneWidget);
      expect(find.text('сделано 0 из 1'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));

      await disposeWithDb(tester, db);
    });

    testWidgets('a double tap on save creates one card', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('card_title')), 'Отчёт');
      await tester.pump();
      final save = find.widgetWithText(FilledButton, 'Сохранить');
      await tester.tap(save);
      await tester.tap(save, warnIfMissed: false);
      await tester.pumpAndSettle();

      final rows = await tester.runAsync(() => db.select(db.projectCards).get());
      expect(rows!.where((c) => c.title == 'Отчёт').length, 1);
      expect(find.byType(ProjectBoardScreen), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('the card title cannot exceed what the database stores', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('card_title')), 'я' * 300);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      final rows = await tester.runAsync(() => db.select(db.projectCards).get());
      expect(rows!.map((c) => c.title.length), contains(255));

      await disposeWithDb(tester, db);
    });

    testWidgets('a new card is added to the open column', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;

      await tester.pumpWidget(_board(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('card_title')), 'Отчёт');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      expect(find.text('Отчёт'), findsOneWidget);
      expect(find.text('К выполнению · 3'), findsOneWidget);
      final rows = await tester.runAsync(() => db.select(db.projectCards).get());
      final created = rows!.firstWhere((c) => c.title == 'Отчёт');
      expect(created.syncStatus, 'pending_create');
      expect(created.position, 3);

      await disposeWithDb(tester, db);
    });
  });

  group('ProjectsScreen', () {
    Widget screen(AppDatabase db) => wrapApp(
      ProjectsScreen(db: db, userId: 'u1', groupId: 'g1', members: _members),
    );

    testWidgets('empty group shows the empty state', (tester) async {
      usePhoneSize(tester);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(screen(db));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Проектов пока нет'), findsOneWidget);

      await disposeWithDb(tester, db);
    });

    testWidgets('lists projects with progress and my open cards', (tester) async {
      usePhoneSize(tester);
      final db = await tester.runAsync(_seed) as AppDatabase;
      await tester.runAsync(() async {
        await (db.update(db.projectCards)..where((t) => t.id.equals('k2')))
            .write(const ProjectCardsCompanion(assigneeId: Value('u1')));
      });

      await tester.pumpWidget(screen(db));
      await tester.pumpAndSettle();

      // Once as a project row, once as the project of my open card.
      expect(find.text('Курсовой по БД'), findsNWidgets(2));
      expect(find.text('2 участника · сделано 1 из 3'), findsOneWidget);
      expect(find.text('Мои карточки'), findsOneWidget);
      expect(find.text('Скрипт миграций'), findsOneWidget);
      // My done card is not a reminder any more.
      expect(find.text('Выбор темы'), findsNothing);

      await disposeWithDb(tester, db);
    });

    testWidgets('creating a project opens its board', (tester) async {
      usePhoneSize(tester);
      final db = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(screen(db));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('project_title')), 'Доклад');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('project_member_u2')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Сохранить'));
      await tester.pumpAndSettle();

      final project = (await tester.runAsync(() => db.select(db.projects).getSingle()))!;
      expect(project.title, 'Доклад');
      expect(ProjectDao.memberIdsOf(project), ['u1', 'u2']);
      expect(project.syncStatus, 'pending_create');
      expect(find.byType(ProjectBoardScreen), findsOneWidget);

      await disposeWithDb(tester, db);
    });
  });
}
