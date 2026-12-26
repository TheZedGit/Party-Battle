import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/tournament.dart';

Tournament tournament() => Tournament(
  games: ['Word Rush', 'Rank It', 'Trivia'],
  profile: 'Standard',
  teams: ['Κόκκινοι', 'Μπλε'],
  players: [
    ['Α', 'Β', 'Γ'],
    ['Δ', 'Ε', 'Ζ'],
  ],
  first: 0,
);

void earnCards(Tournament match) {
  match.begin([true, true]);
  for (var attempt = 0; attempt < 2; attempt++) {
    match.settle(attempt, 0, 1);
    match.settle(attempt, 1, 1);
  }
  match.complete([2, 2]);
  match.advance();
}

void main() {
  test(
    'contracts need distinct positive attempts and award next-game cards',
    () {
      final match = tournament();
      match.begin([true, true]);
      match.settle(0, 0, 2);
      match.settle(0, 0, 2);
      match.settle(1, 0, 1);
      match.settle(1, 1, 0);
      match.settle(2, 1, 1);
      expect(match.progress, [2, 1]);
      expect(match.rotatedPlayers, [
        ['Γ', 'Α', 'Β'],
        ['Ζ', 'Δ', 'Ε'],
      ]);
      match.complete([3, 1]);
      match.complete([0, 9]);
      expect(match.standings, [3, 0]);
      expect(match.index, 0);
      match.advance();
      match.advance();
      expect(match.index, 1);
      expect(match.first, 1);
      expect(match.cards, [true, false]);
      match.begin([false, false]);
      expect(match.progress, [0, 0]);
      expect(match.rotatedPlayers.first, ['Γ', 'Α', 'Β']);
      match.complete([0, 0]);
      match.advance();
      expect(match.cards, [false, false]);
      expect(match.standings, [4, 1]);
      match.begin([true, true]);
      expect(match.contracts, [false, false]);
      match.complete([0, 1]);
      match.advance();
      expect(match.finished, true);
      expect(match.standings, [4, 4]);
    },
  );

  test(
    'technical cancellation refunds and a successful card adds one once',
    () {
      final match = tournament();
      earnCards(match);
      match.begin([true, true]);
      match.commit(0, 0, true);
      match.commit(0, 1, true);
      expect(match.cards, [false, false]);
      match.cancel(0);
      match.cancel(0);
      expect(match.cards, [true, true]);
      match.commit(0, 0, true);
      match.commit(0, 1, true);
      expect(match.settle(0, 0, 4), 1);
      expect(match.settle(0, 0, 4), 0);
      expect(match.settle(0, 1, 0), 0);
      expect(match.progress, [1, 0]);
      expect(match.cards, [false, false]);
    },
  );

  testWidgets('handoff conceals choices until both teams lock', (tester) async {
    final match = tournament();
    earnCards(match);
    match.begin([true, true]);
    var starts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TournamentScope(
          tournament: match,
          child: Scaffold(
            body: PowerStart(
              attempt: 0,
              teams: [0, 1],
              onStart: () => starts++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Έναρξη'));
    await tester.pumpAndSettle();
    expect(find.text('Χρήση κάρτας'), findsNothing);
    await tester.tap(find.text('Συνέχεια'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Χρήση κάρτας'));
    await tester.pumpAndSettle();
    expect(match.cards, [true, true]);
    expect(find.text('Χρήση κάρτας'), findsNothing);
    expect(find.textContaining('Κόκκινοι'), findsNothing);
    expect(starts, 0);
    await tester.tap(find.text('Συνέχεια'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Κράτηση κάρτας'));
    await tester.pumpAndSettle();
    expect(match.cards, [false, true]);
    expect(find.textContaining('Κόκκινοι'), findsOneWidget);
    expect(starts, 0);
    await tester.tap(find.text('Συνέχεια'));
    await tester.pumpAndSettle();
    expect(starts, 1);
  });
}
