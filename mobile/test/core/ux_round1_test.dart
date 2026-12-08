import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/widgets/ui/charts.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/features/college/data/college_repository.dart';
import 'package:studyplan/features/schedule/presentation/screens/schedule_exchange_screen.dart';

import '../group/group_test_utils.dart';

/// Regressions from the first UX walkthrough that have no better home.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a filter chip in a Wrap is as wide as its label, not the row', (tester) async {
    await tester.pumpWidget(wrapApp(Scaffold(
      body: SizedBox(
        width: 360,
        child: Wrap(
          children: [
            AppFilterChip(label: 'Айгерим', selected: true, checkmark: true, onTap: () {}),
            AppFilterChip(label: 'Данияр', selected: false, checkmark: true, onTap: () {}),
          ],
        ),
      ),
    )));

    final first = tester.getSize(find.byType(AppFilterChip).first);
    final second = tester.getSize(find.byType(AppFilterChip).last);
    expect(first.width, lessThan(140));
    expect(second.width, lessThan(140));
    // Both fit on one line.
    expect(
      tester.getTopLeft(find.byType(AppFilterChip).first).dy,
      tester.getTopLeft(find.byType(AppFilterChip).last).dy,
    );
    // Only the selected toggle carries the check mark.
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('a chart with one or two columns keeps them narrow', (tester) async {
    await tester.pumpWidget(wrapApp(const Scaffold(
      body: SizedBox(
        width: 360,
        child: ColumnChart(max: 2, bars: [ChartBar('A', 2), ChartBar('B', 1)]),
      ),
    )));

    expect(tester.getSize(find.text('A')).width, lessThanOrEqualTo(kChartColumnWidth));
    expect(tester.getTopLeft(find.text('B')).dx, lessThan(2 * kChartColumnWidth));
  });

  testWidgets('long bar labels use the free width instead of being cut at 120 px', (tester) async {
    await tester.pumpWidget(wrapApp(const Scaffold(
      body: SizedBox(
        width: 600,
        child: BarList(max: 100, bars: [ChartBar('History of Kazakhstan', 90)]),
      ),
    )));

    final label = tester.renderObject<RenderBox>(find.text('History of Kazakhstan'));
    expect(label.size.width, greaterThan(120));
    expect(tester.widget<Text>(find.text('History of Kazakhstan')).maxLines, 2);
  });

  testWidgets('timetable exchange shows a summary and buttons; the code is hidden until asked for', (tester) async {
    usePhoneSize(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await db.into(db.subjects).insert(SubjectsCompanion.insert(
        id: 's1',
        userId: 'u1',
        title: 'Databases',
        updatedAt: BigInt.one,
      ));
      await db.into(db.lessons).insert(LessonsCompanion.insert(
        id: 'l1',
        subjectId: 's1',
        userId: 'u1',
        dayOfWeek: 1,
        startTime: '09:00',
        endTime: '10:20',
        updatedAt: BigInt.one,
      ));
    });

    await tester.pumpWidget(wrapApp(ScheduleExchangeScreen(db: db, userId: 'u1')));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }

    expect(find.text('Расписание готово к отправке: пар — 1'), findsOneWidget);
    expect(find.text('Скопировать'), findsOneWidget);
    expect(find.text('Поделиться'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);

    await tester.tap(find.byKey(const ValueKey('exchange_toggle_code')));
    await tester.pump();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Скрыть код'), findsOneWidget);

    await disposeWithDb(tester, db);
  });

  test('a snapshot the server no longer has is not served from the cache', () async {
    SharedPreferences.setMockInitialValues({'college.snapshot': '{"subjects":[]}'});
    final db = AppDatabase(NativeDatabase.memory());
    Object? answer = {'snapshot': null};
    final repo = CollegeRepository(
      apiClient: fakeApi({
        'GET /college/snapshot': (options) {
          if (answer == null) throw offline(options);
          return answer;
        },
      }),
      db: db,
    );

    expect(await repo.cachedSnapshot(), isNotNull);
    final result = await repo.loadSnapshot();
    expect(result.snapshot, isNull);
    expect(result.fromCache, isFalse);
    expect(await repo.cachedSnapshot(), isNull);

    // Offline is different: whatever is cached is still shown.
    SharedPreferences.setMockInitialValues({'college.snapshot': '{"subjects":[]}'});
    answer = null;
    final offlineResult = await repo.loadSnapshot();
    expect(offlineResult.fromCache, isTrue);
    expect(offlineResult.snapshot, isNotNull);

    await db.close();
  });
}
