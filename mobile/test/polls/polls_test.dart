import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/features/polls/data/poll.dart';
import 'package:studyplan/features/polls/data/polls_repository.dart';
import 'package:studyplan/features/polls/presentation/screens/polls_screen.dart';

import '../group/group_test_utils.dart';

Map<String, dynamic> _poll({
  String id = 'p1',
  String question = 'Когда консультация?',
  bool anonymous = false,
  bool closed = false,
  List<String> mine = const [],
  bool visible = false,
  String authorId = 'u2',
}) => {
  'id': id,
  'question': question,
  'author_id': authorId,
  'author_name': 'Данияр',
  'is_anonymous': anonymous,
  'is_multiple': false,
  'closes_at': null,
  'closed_at': null,
  'created_at': 1000,
  'is_closed': closed,
  'voters_count': visible ? 2 : 1,
  'members_count': 4,
  'my_option_ids': mine,
  'results_visible': visible,
  'options': [
    {
      'id': 'o1',
      'text': 'Чт 15:00',
      'position': 0,
      if (visible) 'votes': 1,
      if (visible && !anonymous)
        'voters': [
          {'id': 'u2', 'name': 'Данияр'},
        ],
    },
    {
      'id': 'o2',
      'text': 'Пт 13:00',
      'position': 1,
      if (visible) 'votes': 1,
      if (visible && !anonymous)
        'voters': [
          {'id': 'u3', 'name': 'Тимур'},
        ],
    },
  ],
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Poll model', () {
    test('hidden results stay null and survive a JSON round trip', () {
      final poll = Poll.fromJson(_poll());
      expect(poll.resultsVisible, isFalse);
      expect(poll.options.first.votes, isNull);
      expect(poll.options.first.voters, isNull);
      expect(poll.hasVoted, isFalse);

      final again = Poll.fromJson(poll.toJson());
      expect(again.options.first.votes, isNull);
      expect(again.question, poll.question);
    });

    test('visible results carry counts and voter names', () {
      final poll = Poll.fromJson(_poll(visible: true, mine: ['o2']));
      expect(poll.totalVotes, 2);
      expect(poll.options.first.voters, ['Данияр']);
      expect(poll.hasVoted, isTrue);
      expect(Poll.fromJson(poll.toJson()).options.last.voters, ['Тимур']);
    });

    test('a draft is sent trimmed, with the deadline only when set', () {
      final draft = PollDraft(question: ' Q ', options: const [' a ', 'b']);
      expect(draft.toJson(), {
        'question': 'Q',
        'options': ['a', 'b'],
        'is_anonymous': false,
        'is_multiple': false,
      });
      final withDeadline = PollDraft(
        question: 'Q',
        options: const ['a', 'b'],
        closesAt: DateTime.fromMillisecondsSinceEpoch(5000),
      );
      expect(withDeadline.toJson()['closes_at'], 5000);
    });
  });

  group('PollsRepository', () {
    test('refresh caches the list; the cache is read when offline', () async {
      var online = true;
      final repo = PollsRepository(fakeApi({
        'GET /polls': (options) {
          if (!online) throw offline(options);
          return {
            'polls': [_poll()],
          };
        },
      }));

      expect(await repo.loadCached(), isNull);
      expect((await repo.refresh()).single.id, 'p1');

      online = false;
      await expectLater(
        repo.refresh(),
        throwsA(isA<PollsException>()
            .having((e) => e.failure, 'failure', PollsFailure.offline)),
      );
      expect((await repo.loadCached())!.single.question, 'Когда консультация?');
    });

    test('vote posts the option ids and returns the updated poll', () async {
      Object? sent;
      final repo = PollsRepository(fakeApi({
        'POST /polls/p1/vote': (options) {
          sent = options.data;
          return {'poll': _poll(visible: true, mine: ['o1'])};
        },
      }));

      final updated = await repo.vote('p1', ['o1']);

      expect(sent, {
        'option_ids': ['o1'],
      });
      expect(updated.myOptionIds, ['o1']);
    });
  });

  group('PollsScreen', () {
    testWidgets('shows the empty state when the group has no polls', (
      tester,
    ) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {'polls': <Object>[]},
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Опросов пока нет'), findsOneWidget);
    });

    testWidgets('lists polls with status and turnout', (tester) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [
            _poll(),
            _poll(id: 'p2', question: 'Тема доклада', anonymous: true, closed: true, visible: true),
          ],
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Когда консультация?'), findsOneWidget);
      expect(find.text('проголосовали 1 из 4'), findsOneWidget);
      expect(find.text('Открыт'), findsOneWidget);
      expect(find.text('анонимный · проголосовали 2 из 4'), findsOneWidget);
      expect(find.text('Закрыт'), findsOneWidget);
    });

    testWidgets('results appear only after voting', (tester) async {
      usePhoneSize(tester);
      var voted = false;
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [voted ? _poll(visible: true, mine: ['o2']) : _poll()],
        },
        'POST /polls/p1/vote': (_) {
          voted = true;
          return {'poll': _poll(visible: true, mine: ['o2'])};
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Когда консультация?'));
      await tester.pumpAndSettle();

      expect(find.text('Результаты появятся после вашего голоса.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Данияр'), findsNothing);
      final voteButton = find.widgetWithText(FilledButton, 'Проголосовать');
      expect(tester.widget<FilledButton>(voteButton).onPressed, isNull);

      await tester.tap(find.text('Пт 13:00'));
      await tester.pump();
      await tester.tap(voteButton);
      await tester.pumpAndSettle();

      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(find.text('Тимур'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Изменить голос'), findsOneWidget);
    });

    testWidgets('an anonymous poll never shows voter names', (tester) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [_poll(anonymous: true, visible: true, mine: ['o1'])],
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Когда консультация?'));
      await tester.pumpAndSettle();

      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(find.textContaining('Тимур'), findsNothing);
      expect(
        find.text('Одногруппники не видят, кто как проголосовал.'),
        findsOneWidget,
      );
    });

    testWidgets('voting offline explains that a connection is needed', (
      tester,
    ) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [_poll()],
        },
        'POST /polls/p1/vote': (options) => throw offline(options),
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Когда консультация?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Чт 15:00'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Проголосовать'));
      await tester.pumpAndSettle();

      expect(find.textContaining('только онлайн'), findsOneWidget);
    });

    testWidgets('only the author sees close and delete', (tester) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [_poll(authorId: 'u1'), _poll(id: 'p2', question: 'Чужой')],
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Когда консультация?'));
      await tester.pumpAndSettle();
      expect(find.text('Закрыть опрос'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Чужой'));
      await tester.pumpAndSettle();
      expect(find.text('Закрыть опрос'), findsNothing);
    });

    testWidgets('the form refuses the same option twice', (tester) async {
      usePhoneSize(tester);
      final api = fakeApi({
        'GET /polls': (_) => {'polls': <Object>[]},
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Создать опрос'));
      await tester.pumpAndSettle();

      final submit = find.widgetWithText(FilledButton, 'Создать');
      await tester.enterText(find.byKey(const ValueKey('poll_question')), 'Тема проекта?');
      await tester.enterText(find.byKey(const ValueKey('poll_option_0')), 'Чат-бот');
      await tester.enterText(find.byKey(const ValueKey('poll_option_1')), ' чат-бот ');
      await tester.pump();
      expect(find.byKey(const ValueKey('poll_duplicates')), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      await tester.enterText(find.byKey(const ValueKey('poll_option_1')), 'Сайт');
      await tester.pump();
      expect(find.byKey(const ValueKey('poll_duplicates')), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    });

    testWidgets('closing a poll asks first', (tester) async {
      usePhoneSize(tester);
      var closed = 0;
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [_poll(authorId: 'u1')],
        },
        'POST /polls/p1/close': (_) {
          closed++;
          return {'poll': _poll(authorId: 'u1')};
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Когда консультация?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Закрыть опрос'));
      await tester.pumpAndSettle();
      expect(find.text('Закрыть опрос?'), findsOneWidget);
      expect(find.textContaining('открыть опрос снова не получится'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(closed, 0);

      await tester.tap(find.text('Закрыть опрос'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
      await tester.pumpAndSettle();
      expect(closed, 1);
    });

    testWidgets('the form needs a question and two options', (tester) async {
      usePhoneSize(tester);
      Object? sent;
      final api = fakeApi({
        'GET /polls': (_) => {
          'polls': [if (sent != null) _poll(question: 'Новый')],
        },
        'POST /polls': (options) {
          sent = options.data;
          return {'poll': _poll(question: 'Новый')};
        },
      });

      await tester.pumpWidget(
        wrapApp(PollsScreen(apiClient: api, userId: 'u1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      final submit = find.widgetWithText(FilledButton, 'Создать');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('poll_question')), 'Новый');
      await tester.enterText(find.byKey(const ValueKey('poll_option_0')), 'Да');
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('poll_option_1')), 'Нет');
      await tester.pump();
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect((sent as Map)['options'], ['Да', 'Нет']);
      expect(find.text('Новый'), findsOneWidget);
    });
  });
}
