import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/round_ui.dart';
import 'package:party_battle/words.dart';

import 'actions_test.dart' as actions show Fixture;
import 'words_test.dart' as words show Fixture;

void main() {
  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pump();
  }

  /// Lets the clock redraw every second, as it does on a real phone.
  Future<void> wait(WidgetTester t, int seconds) async {
    for (int i = 0; i < seconds; i++) {
      await t.pump(const Duration(seconds: 1));
    }
  }

  group('the guard', () {
    var taps = 0;
    Future<void> show(WidgetTester t, String phase, int? seconds) =>
        t.pumpWidget(
          MaterialApp(
            home: LateTapGuard(
              phase: phase,
              seconds: seconds,
              child: Center(
                child: FilledButton(
                  onPressed: () => taps++,
                  child: const Text('Πάτα'),
                ),
              ),
            ),
          ),
        );
    Future<void> press(WidgetTester t) =>
        t.tap(find.text('Πάτα'), warnIfMissed: false);
    setUp(() => taps = 0);

    testWidgets('drops taps just after the time runs out', (t) async {
      await show(t, 'live', 1);
      await show(t, 'review', null);
      await press(t);
      expect(taps, 0);
      await t.pump(LateTapGuard.hold);
      await press(t);
      expect(taps, 1);
    });

    testWidgets('drops a finger that was already down', (t) async {
      await show(t, 'live', 1);
      final finger = await t.startGesture(t.getCenter(find.text('Πάτα')));
      await show(t, 'live', 10);
      await finger.up();
      await t.pump(LateTapGuard.hold);
      expect(taps, 0);
    });

    testWidgets('never delays a start, a quick answer or the next card', (
      t,
    ) async {
      await show(t, 'countdown', 1);
      await show(t, 'buzz', 10);
      await press(t);
      await show(t, 'answer', 5);
      await press(t);
      await show(t, 'answer', 1);
      await press(t);
      await show(t, 'answer', 1);
      await press(t);
      expect(taps, 4);
    });
  });

  testWidgets('a late tap cannot change the Head Guess review', (t) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActionGame(session: actions.Fixture('Head Guess')),
        ),
      ),
    );
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await wait(t, 3 + 90);
    final row = find.byType(CheckboxListTile).first;
    expect(t.widget<CheckboxListTile>(row).value, isFalse);
    await t.tap(row, warnIfMissed: false);
    await t.pump();
    expect(t.widget<CheckboxListTile>(row).value, isFalse);
    await t.pump(LateTapGuard.hold);
    await t.tap(row);
    await t.pump();
    expect(t.widget<CheckboxListTile>(row).value, isTrue);
  });

  testWidgets('a late Word Rush answer does not score the next word', (
    t,
  ) async {
    final s = words.Fixture(
      'Word Rush',
      (jsonDecode(File('content/el/rush.json').readAsStringSync())['cards']
              as List)
          .cast<Map<String, dynamic>>(),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WordsGame(session: s)),
      ),
    );
    for (final team in s.teams) {
      await tap(t, 'Έτοιμη ομάδα · $team');
    }
    await tap(t, 'Έναρξη');
    await wait(t, 3);
    for (int i = 0; find.textContaining('2/10').evaluate().isEmpty; i++) {
      expect(i, lessThan(30));
      await wait(t, 1);
    }
    await t.tap(find.text('Σωστό'), warnIfMissed: false);
    await t.pump();
    expect(find.textContaining('2/10'), findsOneWidget);
    await t.pump(LateTapGuard.hold);
    await tap(t, 'Σωστό');
    expect(find.textContaining('3/10'), findsOneWidget);
  });
}
