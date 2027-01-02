import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/cue_flash.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/round_ui.dart';

import 'actions_test.dart' as actions;
import 'words_test.dart' as words;

void main() {
  final next = find.text('Χρόνος 10″');
  final correct = find.byKey(const Key('flash-correct'));
  final wrong = find.byKey(const Key('flash-wrong'));

  /// Redraws every second, as the clock does on a real phone.
  Future<void> wait(WidgetTester t, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await t.pump(const Duration(seconds: 1));
    }
  }

  Widget app(Widget game, {bool reader = false, bool active = true}) =>
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
          child: CueFlash(child: child!),
        ),
        home: Scaffold(
          body: TickerMode(enabled: active, child: game),
        ),
      );

  Future<words.Fixture> quiz(WidgetTester t, {bool reader = false}) async {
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
    await t.pumpWidget(app(QuizGame(session: s), reader: reader));
    await words.tap(t, 'Έναρξη');
    await wait(t, 3);
    await words.tap(t, 'Χρόνος 10″');
    return s;
  }

  testWidgets('a decision locks by itself and opens the next question', (
    t,
  ) async {
    final s = await quiz(t);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    expect(correct, findsOneWidget);
    expect(find.text('Σωστά!  +1'), findsOneWidget);
    await wait(t, 2);
    expect(correct, findsNothing);
    expect(s.exposed, hasLength(1));
    await wait(t, 1);
    expect(s.exposed, hasLength(2));
    expect(find.textContaining('  1   •   0  '), findsOneWidget);
    // A press meant for the lock must not start the clock of the next one.
    await t.tap(next, warnIfMissed: false);
    await t.pump();
    expect(next, findsOneWidget);
    await t.pump(LateTapGuard.hold);
    await words.tap(t, 'Χρόνος 10″');
    expect(next, findsNothing);
  });

  testWidgets('the judge can take a decision back in time', (t) async {
    final s = await quiz(t);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Λάθος');
    expect(wrong, findsOneWidget);
    await wait(t, 1);
    await words.tap(t, 'Αλλαγή απόφασης');
    await wait(t, 10);
    await words.tap(t, 'Σωστό');
    await wait(t, 10);
    expect(s.exposed, hasLength(1), reason: 'both captains have to approve');
    for (final team in s.teams) {
      await words.tap(t, 'Έγκριση • $team');
    }
    await words.tap(t, 'Κλείδωμα');
    expect(s.exposed, hasLength(2));
  });

  testWidgets('the first decision again still locks by itself', (t) async {
    final s = await quiz(t);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    await words.tap(t, 'Αλλαγή απόφασης');
    await words.tap(t, 'Σωστό');
    await wait(t, 3);
    expect(s.exposed, hasLength(2));
  });

  testWidgets('a pass and a timeout wait until the answer is read', (t) async {
    final s = await quiz(t);
    await words.tap(t, 'Πάσο');
    expect(wrong, findsNothing);
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
    await words.tap(t, 'Κλείδωμα');
    await words.tap(t, 'Χρόνος 10″');
    await wait(t, 20);
    expect(s.exposed, hasLength(2));
  });

  testWidgets('a screen reader user locks by hand', (t) async {
    final s = await quiz(t, reader: true);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
  });

  testWidgets('a pause holds the decision', (t) async {
    final s = await quiz(t);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    await t.pumpWidget(app(QuizGame(session: s), active: false));
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
    await t.pumpWidget(app(QuizGame(session: s)));
    await wait(t, 3);
    expect(s.exposed, hasLength(2));
  });

  testWidgets('a judge on another phone locks by hand', (t) async {
    final s = await quiz(t);
    LanFrame frame() => t.widget<LanFrame>(find.byType(LanFrame));
    await words.tap(t, 'Απάντησαν');
    frame().judgeActions['Σωστό']!();
    await t.pump();
    expect(frame().seconds, isNull);
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
    frame().judgeActions['Κλείδωμα']!();
    await t.pump();
    expect(s.exposed, hasLength(2));
  });

  testWidgets('connected phones see the countdown of the lock', (t) async {
    await quiz(t);
    LanFrame frame() => t.widget<LanFrame>(find.byType(LanFrame));
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    expect(frame().seconds, 3);
    await wait(t, 2);
    // Their guard drops late taps once a clock at one second disappears.
    expect((frame().phase, frame().seconds), ('review', 1));
    await wait(t, 1);
    expect((frame().phase, frame().seconds), ('read', null));
  });

  testWidgets('a sheet over the game holds the decision', (t) async {
    final s = await quiz(t);
    await words.tap(t, 'Απάντησαν');
    await words.tap(t, 'Σωστό');
    await wait(t, 2);
    final context = t.element(find.byType(QuizGame));
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('Συσκευές'),
    );
    await t.pumpAndSettle();
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
    Navigator.pop(context);
    await t.pumpAndSettle();
    await words.tap(t, 'Αλλαγή απόφασης');
    await wait(t, 10);
    expect(s.exposed, hasLength(1));
  });

  testWidgets('Head Guess flashes without holding the next card', (t) async {
    final s = actions.Fixture('Head Guess');
    await t.pumpWidget(app(ActionGame(session: s)));
    for (final label in ['Έτοιμος', 'Έναρξη']) {
      await words.tap(t, label);
    }
    await wait(t, 3);
    await words.tap(t, 'Σωστό');
    expect(correct, findsOneWidget);
    await words.tap(t, 'Παράβαση');
    expect(correct, findsNothing);
    expect(wrong, findsOneWidget);
    expect(s.revealed, hasLength(3));
    await words.tap(t, 'Πάσο');
    await t.pump(CueFlash.length);
    await t.pump(const Duration(milliseconds: 20));
    expect(wrong, findsNothing);
  });
}
