import 'dart:convert';
import 'dart:async';
import 'package:party_battle/save_store.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/saving_cover.dart';
import 'package:party_battle/tournament.dart';

class _PausedStore implements SaveStore {
  final writeGate = Completer<void>();
  final clearGate = Completer<void>();
  @override
  Future<void> write(Map<String, dynamic> data) => writeGate.future;
  @override
  Future<void> clear() => clearGate.future;
  @override
  Future<void> close() async {}
  @override
  Future<Map<String, dynamic>?> read() async => null;
  @override
  Future<Map<String, Map<String, int>>> readHistory() async => {};
  @override
  Future<void> addHistory(String deck, Map<String, int> cards) async {}
}

void main() {
  final raw = File('content/el/wordplay.json').readAsStringSync();
  const teams = ['A', 'B'];
  testWidgets('save acknowledgement waits for SQLite, including final delete', (
    t,
  ) async {
    final catalog = (await t.runAsync(Catalog.load))!;
    final deck = Deck.fromJson(raw);
    final store = _PausedStore();
    final journal = Recovery(store, deck, catalog);
    await t.pumpWidget(
      PartyBattle(deck: deck, catalog: catalog, recovery: journal),
    );
    journal.save({
      'mode': 'single',
      'attempt': {'turn': 1},
    });
    await t.pump();
    // A normal write is over by now. The screen stays, without taking taps.
    expect(find.byKey(const Key('saving-match')), findsNothing);
    final game = find.byKey(const Key('Rapid Quiz'));
    await t.ensureVisible(game);
    await t.pump();
    await t.tap(game, warnIfMissed: false);
    await t.pump(SavingCover.patience);
    expect(find.byKey(const Key('continue')), findsNothing);
    expect(find.byKey(const Key('saving-match')), findsOneWidget);
    journal.clear();
    store.writeGate.complete();
    await t.pump();
    expect(journal.saving.value, isTrue);
    store.clearGate.complete();
    await t.pumpAndSettle();
    expect(journal.saving.value, isFalse);
    expect(find.byKey(const Key('saving-match')), findsNothing);
  });
  const players = [
    ['a', 'b'],
    ['c', 'd'],
  ];
  test(
    'resume keeps locked scores and replaces the interrupted Wordplay card',
    () {
      final deck = Deck.fromJson(raw);
      final g = MatchGame(deck, catalogCategories, 'Standard', first: 0);
      g.start(2);
      g.mark(Outcome.correct);
      g.tick(60);
      g.confirm();
      g.start(3);
      g.mark(Outcome.correct);
      final current = g.current!.target;
      final fresh = Deck.fromJson(raw)..restoreHistory(deck.history);
      final resumed = MatchGame.restore(
        fresh,
        jsonDecode(jsonEncode(g.checkpoint())),
      );
      expect(resumed.scores, [2, 0]);
      expect(resumed.turn, 1);
      expect(resumed.current, isNull);
      expect(resumed.points, 0);
      resumed.start(1);
      expect(resumed.current!.target, isNot(current));
    },
  );
  test('refund only unsettled Power Card and never settle twice', () {
    final t = Tournament(
      games: ['Head Guess', 'Wordplay', 'Charades'],
      profile: 'Standard',
      teams: teams,
      players: players,
      first: 0,
    );
    t.begin([true, true]);
    for (final i in [0, 1, 2, 3]) {
      t.settle(i, i % 2, 1);
    }
    t.complete([2, 2]);
    t.advance();
    t.begin([true, true]);
    t.commit(0, 1, true);
    expect(t.settle(0, 1, 2), 1);
    t.commit(1, 0, true);
    final restored = Tournament.restore(jsonDecode(jsonEncode(t.snapshot())));
    expect(restored.cards, [true, false]);
    expect(restored.standings, [1, 1]);
    expect(restored.progress, [0, 1]);
    expect(restored.settle(0, 1, 2), 0);
  });
  testWidgets(
    'cold launch resumes a local match privately, confirmed exit clears it',
    (tester) async {
      final catalog = await tester.runAsync(Catalog.load);
      final deck = Deck.fromJson(raw);
      final game = MatchGame(deck, catalogCategories, 'Standard', first: 0)
        ..start(2);
      final secret = game.current!.target;
      final recovery = Recovery(null, deck, catalog!);
      recovery.save({
        'mode': 'single',
        'teams': teams,
        'players': players,
        'profile': 'Standard',
        'game': 'Wordplay',
        'categories': catalogCategories.toList(),
        'first': 0,
        'attempt': game.checkpoint(),
      });
      final snapshot = jsonDecode(jsonEncode(recovery.pending));
      expect(jsonEncode(snapshot), isNot(contains(secret)));
      final fresh = Deck.fromJson(raw);
      final restored = Recovery(null, fresh, catalog, initial: snapshot);
      await tester.pumpWidget(
        PartyBattle(deck: fresh, catalog: catalog, recovery: restored),
      );
      await tester.pumpAndSettle();
      expect(find.text(secret), findsNothing);
      await tester.tap(find.byKey(const Key('resume-match')));
      await tester.pumpAndSettle();
      expect(find.text('Έτοιμος'), findsOneWidget);
      expect(find.text(secret), findsNothing);
      await tester.tap(find.text('Έξοδος από την παρτίδα'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Έξοδος'));
      await tester.pumpAndSettle();
      expect(restored.pending, isNull);
    },
  );
}
