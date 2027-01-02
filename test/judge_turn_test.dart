import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/judge.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/words.dart';

import 'actions_test.dart' as actions;
import 'words_test.dart' as words;

void main() {
  const channel = MethodChannel('party_battle/judge');
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  final starts = <String>[];
  var allowed = true;

  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    starts.clear();
    allowed = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'permission') return allowed;
      if (call.method == 'start') starts.add(call.arguments['id'] as String);
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final open = find.text('Έναρξη μικροφώνου');
  final listening = find.text('Το μικρόφωνο ακούει');

  Future<void> show(
    WidgetTester t, {
    String? card,
    Object? turn,
    int seconds = 10,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: card == null
              ? const SizedBox()
              : JudgePanel(
                  card: card,
                  game: 'Head Guess',
                  words: const ['λέξη'],
                  seconds: seconds,
                  turn: turn,
                ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> press(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pump();
    await t.pump();
  }

  testWidgets('one press covers every card of the turn', (t) async {
    final turn = Object();
    await show(t, card: 'a', turn: turn);
    expect(starts, isEmpty);
    await press(t, open);
    expect(starts, hasLength(1));
    await show(t, card: 'b', turn: turn);
    expect(starts, hasLength(2));
    expect(starts.toSet(), hasLength(2), reason: 'late text must not match');
    expect(listening, findsOneWidget);
    // The judge decides, then reads the next question.
    await show(t);
    await show(t, card: 'c', turn: turn);
    expect(starts, hasLength(3));
    expect(listening, findsOneWidget);
  });

  testWidgets('the next turn starts with the microphone closed', (t) async {
    final first = Object(), second = Object();
    await show(t, card: 'a', turn: first);
    await press(t, open);
    await show(t, card: 'b', turn: second);
    expect(starts, hasLength(1));
    expect(open, findsOneWidget);
    // Going back must not revive it either.
    await show(t, card: 'c', turn: first);
    expect(starts, hasLength(1));
  });

  testWidgets('closing it by hand lasts for the turn', (t) async {
    final turn = Object();
    await show(t, card: 'a', turn: turn);
    await press(t, open);
    await press(t, find.text('Διακοπή μικροφώνου'));
    await show(t, card: 'b', turn: turn);
    expect(starts, hasLength(1));
    expect(open, findsOneWidget);
  });

  testWidgets('leaving the app closes it for the turn', (t) async {
    final turn = Object();
    await show(t, card: 'a', turn: turn);
    await press(t, open);
    // The pause screen has replaced the card by the time the app is hidden.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await show(t);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await show(t, card: 'a', turn: turn);
    expect(starts, hasLength(1));
    expect(open, findsOneWidget);
  });

  testWidgets('a refused microphone is not asked for again', (t) async {
    allowed = false;
    final turn = Object();
    await show(t, card: 'a', turn: turn);
    await press(t, open);
    allowed = true;
    await show(t, card: 'b', turn: turn);
    expect(starts, isEmpty);
    expect(open, findsOneWidget);
  });

  testWidgets('a round that runs out keeps the choice for the turn', (t) async {
    final turn = Object();
    await show(t, card: 'a', turn: turn, seconds: 2);
    await press(t, open);
    await t.pump(const Duration(seconds: 2));
    expect(listening, findsNothing);
    await show(t);
    await show(t, card: 'b', turn: turn);
    expect(starts, hasLength(2));
  });

  testWidgets('Rapid Fire listens to all three questions after one press', (
    t,
  ) async {
    final s = words.Fixture('Rapid Quiz', [
      for (final level in ['Easy', 'Medium', 'Hard'])
        for (var i = 0; i < 3; i++)
          {
            'id': '$level-$i',
            'level': level,
            'prompt': 'Ερώτηση $level $i',
            'answer': 'Απάντηση',
          },
    ]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    Future<void> question() async {
      await words.tap(t, 'Χρόνος 10″');
      await t.pump();
      await t.pump();
    }

    Future<void> answer() async {
      await words.tap(t, 'Απάντησαν');
      await words.tap(t, 'Σωστό');
      await words.tap(t, 'Κλείδωμα');
    }

    await words.tap(t, 'Έτοιμοι');
    await words.tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await question();
    await words.tap(t, 'Έναρξη μικροφώνου');
    await t.pump();
    expect(starts, hasLength(1));
    for (var n = 2; n <= 3; n++) {
      await answer();
      expect(find.byType(JudgePanel), findsNothing);
      await question();
      expect(starts, hasLength(n));
      expect(listening, findsOneWidget);
    }
    await answer();
    await words.tap(t, 'Έτοιμοι');
    await words.tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await question();
    expect(starts, hasLength(3), reason: 'the other team opens its own');
    expect(open, findsOneWidget);
  });

  // One turn can pass to the other team. That team opens its own microphone.
  Future<void> opensOnce(WidgetTester t) async {
    final before = starts.length;
    expect(open, findsOneWidget, reason: 'closed for the other team');
    await words.tap(t, 'Έναρξη μικροφώνου');
    await t.pump();
    expect(starts, hasLength(before + 1));
  }

  testWidgets('every buzzer question starts with the microphone closed', (
    t,
  ) async {
    final s = words.Fixture('Rapid Quiz', [
      for (final (level, count) in [('Easy', 12), ('Medium', 7), ('Hard', 4)])
        for (var i = 0; i < count; i++)
          {
            'id': '$level-$i',
            'level': level,
            'prompt': 'Ερώτηση $level $i',
            'answer': 'Απάντηση',
          },
    ]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    for (var i = 0; i < 15; i++) {
      if (i >= 12) {
        for (final team in s.teams) {
          await words.tap(t, 'Έτοιμη ομάδα · $team');
        }
      } else if (i % 3 == 0) {
        await words.tap(t, 'Έτοιμοι');
      }
      if (i >= 12 || i % 3 == 0) {
        await words.tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }
      await words.tap(t, i < 12 ? 'Χρόνος 10″' : s.teams[i % 2]);
      await t.pump();
      if (i >= 12) await opensOnce(t);
      await words.tap(t, 'Απάντησαν');
      await words.tap(t, 'Σωστό');
      await words.tap(t, 'Κλείδωμα');
    }
    expect(starts, hasLength(3));
  });

  testWidgets('the rebound team opens its own microphone', (t) async {
    final s = actions.Fixture('Ten Seconds');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActionGame(session: s)),
      ),
    );
    final rebound = find.text('Comeback Rebound');
    // The first team scores. Every later card is missed, until the team that
    // leads misses and the other one gets its chance.
    for (var turn = 0; turn < 8 && rebound.evaluate().isEmpty; turn++) {
      for (final label in ['Έτοιμος', 'Έναρξη']) {
        await words.tap(t, label);
      }
      await t.pump(const Duration(seconds: 3));
      await words.tap(t, 'Έναρξη 10″');
      await t.pump();
      await opensOnce(t);
      await words.tap(t, turn == 0 ? 'Τρεις σωστές' : 'Πάσο');
      await words.tap(t, 'Κλείδωμα σκορ');
    }
    expect(rebound, findsOneWidget);
    await words.tap(t, 'Έναρξη 30″');
    await t.pump();
    await opensOnce(t);
  });

  testWidgets('the stealing team opens its own microphone', (t) async {
    final s = words.Fixture(
      'Popular Answer',
      List.generate(4, (i) => words.survey()..['id'] = 'test-$i'),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WordsGame(session: s)),
      ),
    );
    await words.tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await opensOnce(t);
    await t.pump(const Duration(seconds: 20));
    await words.tap(t, 'Κλέψιμο');
    await t.pump();
    await opensOnce(t);
  });

  testWidgets('Head Guess keeps listening from word to word', (t) async {
    final s = actions.Fixture('Head Guess');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActionGame(session: s)),
      ),
    );
    Future<void> tap(String label) => words.tap(t, label);
    await tap('Έτοιμος');
    await tap('Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await tap('Έναρξη μικροφώνου');
    await t.pump();
    for (var n = 2; n <= 4; n++) {
      await tap(n.isEven ? 'Σωστό' : 'Πάσο');
      await t.pump();
      await t.pump();
      expect(starts, hasLength(n));
    }
  });
}
