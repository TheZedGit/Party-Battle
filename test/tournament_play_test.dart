import 'words_test.dart' show readyRush;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/tournament.dart';

void main() {
  testWidgets('Real tournament awards, spends and clears both Power Cards', (
    tester,
  ) async {
    final catalog = await tester.runAsync(Catalog.load);
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    var journal = Recovery(null, deck, catalog!);
    await tester.pumpWidget(
      PartyBattle(deck: deck, catalog: catalog, recovery: journal),
    );

    Finder keyed(String key) => find.byKey(Key(key));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump();
    }

    Future<void> tapKey(Key key) => tap(find.byKey(key));
    Future<void> button(String label) => tap(find.text(label));
    Future<void> relaunch() async {
      final saved = journal.pending!;
      await tester.pumpWidget(const SizedBox());
      final fresh = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final nextCatalog = (await tester.runAsync(Catalog.load))!;
      journal = Recovery(null, fresh, nextCatalog, initial: saved);
      await tester.pumpWidget(
        PartyBattle(deck: fresh, catalog: nextCatalog, recovery: journal),
      );
      await tester.pumpAndSettle();
      await tap(keyed('resume-match'));
      await tester.pumpAndSettle();
    }

    Future<void> next() async {
      await tap(keyed('tournament-next'));
      await tester.pumpAndSettle();
    }

    Future<void> startAction() async {
      await button('Έτοιμος');
      await tapKey(PowerStart.startKey);
      await tester.pump(const Duration(seconds: 3));
    }

    Tournament match() =>
        tester.widget<TournamentScope>(find.byType(TournamentScope)).tournament;

    await tap(keyed('tournament'));
    await tester.pumpAndSettle();
    for (final game in ['Head Guess', 'Word Rush', 'Charades']) {
      await tap(keyed('tournament-select-$game'));
    }
    await next();
    await next();
    await next();
    for (var team = 0; team < 2; team++) {
      await tap(keyed('tournament-contract-$team'));
    }
    await next();

    var tournament = match();
    expect(tournament.game, 'Head Guess');
    expect(tournament.contracts, [true, true]);
    for (var attempt = 0; attempt < 4; attempt++) {
      await startAction();
      await button('Σωστό');
      if (attempt == 1) {
        final previous = tournament.progress;
        await relaunch();
        tournament = match();
        expect(tournament.progress, previous);
        await startAction();
        await button('Σωστό');
      }
      await tester.pump(const Duration(seconds: 45));
      await button('Κλείδωμα σκορ');
    }
    expect(tournament.progress, [2, 2]);
    expect(tournament.cards, [true, true]);
    expect(tournament.standings, [1, 1]);
    await relaunch();
    expect(
      find.text('Κέρδισε Power Card για το επόμενο παιχνίδι.'),
      findsNWidgets(2),
    );

    await next();
    for (var team = 0; team < 2; team++) {
      expect(
        tester.widget<SwitchListTile>(keyed('tournament-contract-$team')).value,
        isFalse,
      );
    }
    await next();
    expect(match().game, 'Word Rush');
    tournament = match();
    expect(tournament.contracts, [false, false]);
    final winner = tournament.first;
    await readyRush(tester, tournament.teams);
    await tapKey(PowerStart.startKey);
    for (final team in tournament.teams) {
      await tester.pumpAndSettle();
      final handoff = find.byKey(PowerStart.handoffKey);
      expect(
        find.descendant(of: handoff, matching: find.textContaining(team)),
        findsOneWidget,
      );
      await tapKey(PowerStart.handoffConfirmKey);
      await tester.pumpAndSettle();
      await tapKey(PowerStart.useKey);
    }
    await tester.pumpAndSettle();
    final reveal = find.byKey(PowerStart.revealKey);
    expect(
      find.descendant(
        of: reveal,
        matching: find.text(tournament.teams.join(' • ')),
      ),
      findsOneWidget,
    );
    await tapKey(PowerStart.revealConfirmKey);
    await tester.pumpAndSettle();
    expect(tournament.cards, [false, false]);
    await tester.pump(const Duration(seconds: 3));
    await button('Σωστό');
    for (var answer = 1; answer < 10; answer++) {
      await button('Πάσο');
    }
    await button('Κλείδωμα σκορ');

    await relaunch();
    tournament = match();
    expect(tournament.cards, [false, false]);
    for (var duel = 1; duel < 4; duel++) {
      await readyRush(tester, tournament.teams);
      await tapKey(PowerStart.startKey);
      await tester.pump(const Duration(seconds: 3));
      for (var answer = 0; answer < 10; answer++) {
        await tester.pump(const Duration(seconds: 15));
      }
      await button('Κλείδωμα σκορ');
    }
    final rushStandings = winner == 0 ? [4, 1] : [1, 4];
    expect(tournament.standings, rushStandings);
    expect(tournament.progress, [0, 0]);

    await next();
    expect(keyed('tournament-contract-0'), findsNothing);
    expect(keyed('tournament-contract-1'), findsNothing);
    await next();
    expect(match().game, 'Charades');
    expect(match().standings, rushStandings);
    expect(match().cards, [false, false]);
    for (var attempt = 0; attempt < 6; attempt++) {
      await startAction();
      await button('Εγκατάλειψη');
      await button('Κλείδωμα σκορ');
    }
    await next();
    expect(find.text('Νίκη • ${tournament.teams[winner]}'), findsWidgets);
    expect(journal.pending, isNull);
    expect(tournament.standings, winner == 0 ? [5, 2] : [2, 5]);
    final rushResult = find.widgetWithText(ListTile, 'Word Rush');
    expect(
      find.descendant(
        of: rushResult,
        matching: find.text(winner == 0 ? '2 – 0' : '0 – 2'),
      ),
      findsOneWidget,
    );

    await next();
    expect(find.byType(TournamentScope), findsNothing);
    expect(find.text('0 / 5 επιλεγμένα'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(keyed('tournament-next')).onPressed,
      isNull,
    );
  });
}
