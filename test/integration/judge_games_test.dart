import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/judge.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/words.dart';

import '../actions_test.dart' as actions;
import '../words_test.dart' as words;

class _BuzzerFixture extends words.Fixture {
  _BuzzerFixture(super.game, super.cards);

  @override
  Map<String, dynamic> get resume => {
    'index': 12,
    'scores': [0, 0],
    'streak': 0,
    'rapidPoints': 0,
  };
}

void main() {
  const channel = MethodChannel('party_battle/judge');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  String? recognition;
  setUp(() {
    recognition = null;
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'uptime') return 123456;
      if (call.method == 'start') {
        recognition = call.arguments['id'] as String;
      }
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> speak(WidgetTester t, String text) async {
    await words.tap(t, 'Έναρξη μικροφώνου');
    final response = Completer<void>();
    messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('text', {'id': recognition!, 'text': text}),
      ),
      (_) => response.complete(),
    );
    await response.future;
    await t.pump();
  }

  testWidgets('Judge is restricted to timed answers in action games', (
    t,
  ) async {
    final judge = find.byType(JudgePanel);
    Future<void> tap(String label) async {
      final button = find.text(label);
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump();
    }

    for (final game in ['Head Guess', 'Charades', 'Ten Seconds']) {
      final s = actions.Fixture(game);
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(game),
          home: Scaffold(body: ActionGame(session: s)),
        ),
      );
      expect(judge, findsNothing);
      await tap('Έτοιμος');
      await tap('Έναρξη');
      expect(judge, findsNothing);
      await t.pump(const Duration(seconds: 3));
      if (game == 'Ten Seconds') {
        expect(judge, findsNothing);
        await tap('Έναρξη 10″');
      }
      final panel = t.widget<JudgePanel>(judge);
      final card = s.cards.firstWhere((row) => row['id'] == s.revealed.single);
      final expected = switch (game) {
        'Head Guess' => [card['target'], ...card['aliases'] as List],
        'Ten Seconds' => card['examples'],
        _ => <String>[],
      };
      expect(panel.words, expected);
      expect(t.widget<LanFrame>(find.byType(LanFrame)).judgeWords, expected);
      await tap(game == 'Ten Seconds' ? 'Τρεις σωστές' : 'Σωστό');
      if (game == 'Head Guess') {
        expect(t.widget<JudgePanel>(judge).card, isNot(panel.card));
        await t.pump(const Duration(seconds: 90));
      }
      expect(judge, findsNothing);
      expect(t.widget<LanFrame>(find.byType(LanFrame)).judgeWords, isNull);
    }
  });

  for (final game in [
    'Rapid Quiz',
    'Rank It',
    'Popular Answer',
    'Word Rush',
    'Fastest Finger',
  ]) {
    testWidgets('$game exposes the right timed Judge panel', (t) async {
      final judge = find.byType(JudgePanel);
      final buzzer = game == 'Fastest Finger';
      final quiz = game == 'Rapid Quiz' || game == 'Rank It' || buzzer;
      final cards = List.generate(
        4,
        (i) => switch (game) {
          'Popular Answer' => words.survey()..['id'] = 'survey-$i',
          'Word Rush' => {
            'id': 'rush-$i',
            'prompt': 'Πρόκληση',
            'validityRule': 'Κανόνας',
            'examples': ['καρέκλα'],
          },
          'Rank It' => {
            'id': 'rank-$i',
            'level': 'Easy',
            'criterion': 'Σειρά',
            'items': [
              {'label': 'πρώτο', 'value': 1},
              {'label': 'δεύτερο', 'value': 2},
            ],
          },
          _ => {
            'id': 'quiz-$i',
            'level': buzzer ? 'Medium' : 'Easy',
            'prompt': 'Ερώτηση',
            'answer': 'Απάντηση',
            'aliases': ['Συνώνυμο'],
          },
        },
      );
      final s = buzzer
          ? _BuzzerFixture('Rapid Quiz', cards)
          : words.Fixture(game, cards);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: quiz ? QuizGame(session: s) : WordsGame(session: s),
          ),
        ),
      );
      Future<void> tap(String label) => words.tap(t, label);
      expect(judge, findsNothing);
      if (buzzer) {
        for (final team in s.teams) {
          await tap('Έτοιμη ομάδα · $team');
        }
      } else if (quiz && game == 'Rank It') {
        await tap('Έτοιμοι');
      }
      if (game == 'Word Rush') await words.readyRush(t, s.teams);
      await tap('Έναρξη');
      expect(judge, findsNothing);
      await t.pump(const Duration(seconds: 3));
      if (game == 'Rank It') {
        expect(judge, findsNothing);
        return;
      }
      if (game == 'Rapid Quiz' || buzzer) {
        expect(judge, findsNothing);
        await tap(buzzer ? s.teams.first : 'Χρόνος 10″');
      }
      expect(t.widget<JudgePanel>(judge).words, switch (game) {
        'Rapid Quiz' || 'Fastest Finger' => ['Απάντηση', 'Συνώνυμο'],
        'Word Rush' => ['5', 'καρέκλα'],
        _ => <String>[],
      });
      expect(
        t.widget<LanFrame>(find.byType(LanFrame)).judgeWords,
        game == 'Rapid Quiz' ? ['Απάντηση', 'Συνώνυμο'] : null,
      );
      if (game == 'Word Rush') {
        final first = t.widget<JudgePanel>(judge);
        await speak(t, 'καρέκλα');
        await tap('Σωστό');
        expect(t.widget<JudgePanel>(judge).card, isNot(first.card));
        expect(t.widget<JudgePanel>(judge).previous, {'καρεκλα'});
        for (var turn = 1; turn < 10; turn++) {
          await tap('Πάσο');
        }
        expect(judge, findsNothing);
        await tap('Κλείδωμα σκορ');
        await words.readyRush(t, s.teams);
        await tap('Έναρξη');
        await t.pump(const Duration(seconds: 3));
        expect(t.widget<JudgePanel>(judge).previous, isEmpty);
      } else if (game == 'Popular Answer') {
        await speak(t, 'Όρος 0');
        expect(find.byType(TextField), findsNothing);
        await tap('Χρήση πρότασης');
        final input = find.byType(TextField);
        expect(t.widget<TextField>(input).controller!.text, 'Όρος 0');
        await t.enterText(input, 'Όρος 1');
        await tap('Έλεγχος');
        expect(find.textContaining('Θέση 2 · Λέξη 1 · +4'), findsOneWidget);
        expect(find.text('Λέξη 0'), findsNothing);
      } else {
        await speak(t, 'Συνώνυμο');
        expect(find.text('Αναγνωρίστηκε αποδεκτή απάντηση.'), findsOneWidget);
        expect(find.text('Συνώνυμο'), findsNothing);
        await tap('Απάντησαν');
        expect(judge, findsNothing);
      }
    });
  }
}
