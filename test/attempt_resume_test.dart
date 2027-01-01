import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/words.dart';

Session session(
  String game,
  List<RowData> cards, {
  RowData? resume,
  void Function(RowData)? checkpoint,
  void Function(RowData)? seen,
}) => Session(
  game: game,
  profile: 'Standard',
  teams: const ['Team A', 'Team B'],
  players: const [
    ['Alice'],
    ['Bob'],
  ],
  cards: cards,
  first: 0,
  finish: (_) {},
  seen: seen ?? (_) {},
  resume: resume,
  checkpoint: checkpoint,
);

Future<void> open(WidgetTester t, Widget game) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: game)));
}

Future<void> tap(WidgetTester t, String label) async {
  final finder = find.text(label);
  await t.ensureVisible(finder);
  await t.tap(finder);
  await t.pump();
}

void main() {
  testWidgets(
    'Rapid Quiz retains locked progress across an interrupted question',
    (t) async {
      RowData? saved;
      final easy = {
        'id': 'e',
        'level': 'Easy',
        'prompt': 'Easy',
        'answer': '1',
      };
      final medium = {
        'id': 'm',
        'level': 'Medium',
        'prompt': 'Medium',
        'answer': '2',
      };
      final fresh = {...medium, 'id': 'new', 'prompt': 'Fresh medium'};
      await open(
        t,
        QuizGame(
          session: session('Rapid Quiz', [
            easy,
            medium,
          ], checkpoint: (data) => saved = data),
        ),
      );
      await tap(t, 'Έτοιμοι');
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await tap(t, 'Χρόνος 10″');
      await tap(t, 'Απάντησαν');
      await tap(t, 'Σωστό');
      await tap(t, 'Κλείδωμα');
      await tap(t, 'Έτοιμοι');
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Medium'), findsOneWidget);
      expect(saved, {
        'index': 1,
        'scores': [1, 0],
        'streak': 1,
        'rapidPoints': 1,
      });

      await open(
        t,
        QuizGame(
          session: session('Rapid Quiz', [fresh, medium], resume: saved),
        ),
      );
      expect(find.text('Έτοιμοι'), findsOneWidget);
      expect(find.text('Medium'), findsNothing);
      await tap(t, 'Έτοιμοι');
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Fresh medium'), findsOneWidget);
    },
  );

  testWidgets('Ten Seconds keeps the rebound with its original prompt', (
    t,
  ) async {
    final original = {
      'id': 'old',
      'prompt': 'Original',
      'validityRule': 'Rule',
      'examples': ['Example'],
    };
    final fresh = {'id': 'new', 'prompt': 'Fresh'};
    RowData? saved;
    await open(
      t,
      ActionGame(
        session: session(
          'Ten Seconds',
          [fresh, original],
          resume: {
            'turn': 3,
            'scores': [2, 0],
            'reboundCardId': 'old',
          },
          checkpoint: (data) => saved = data,
        ),
      ),
    );
    expect(find.text('Comeback Rebound'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    await tap(t, 'Έναρξη 30″');
    await tap(t, 'Σωστό');
    await tap(t, 'Κλείδωμα σκορ');
    expect(saved, {
      'turn': 4,
      'scores': [2, 1],
    });

    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Fresh'), findsOneWidget);
  });

  testWidgets(
    'Word Rush begins the remaining round with the first fresh card',
    (t) async {
      final cards = List.generate(
        4,
        (i) => {'id': '$i', 'prompt': 'Prompt $i', 'validityRule': 'Rule'},
      );
      final revealed = <RowData>[];
      RowData? saved;
      await open(
        t,
        WordsGame(
          session: session(
            'Word Rush',
            cards,
            resume: {
              'round': 1,
              'scores': [2, 1],
            },
            checkpoint: (data) => saved = data,
            seen: revealed.add,
          ),
        ),
      );
      for (final team in ['Team A', 'Team B']) {
        await tap(t, 'Έτοιμη ομάδα · $team');
      }
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      expect(revealed, [cards.first]);
      for (var i = 0; i < 10; i++) {
        await tap(t, 'Πάσο');
      }
      await tap(t, 'Κλείδωμα σκορ');
      expect(saved, {
        'round': 2,
        'scores': [2, 1],
      });
    },
  );
  testWidgets('Rank It Expert shows all six rows on a small Android viewport', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final card = <String, dynamic>{
      'id': 'rank-expert',
      'level': 'Expert',
      'criterion': 'Από τα περισσότερα στα λιγότερα τεμάχια.',
      'direction': 'descending',
      'items': [
        for (int i = 1; i <= 6; i++) {'label': 'Επιλογή $i', 'value': i},
      ],
    };
    await open(
      t,
      QuizGame(
        session: session(
          'Rank It',
          [card],
          resume: {
            'index': 6,
            'scores': [0, 0],
            'streak': 0,
            'rapidPoints': 0,
          },
        ),
      ),
    );
    await tap(t, 'Έτοιμοι');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (int i = 1; i <= 6; i++) {
      expect(find.text('Επιλογή $i').hitTestable(), findsOneWidget);
    }
    expect(find.text('Υποβολή').hitTestable(), findsOneWidget);
  });
}
