import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/game_art.dart';
import 'package:party_battle/lobby.dart';
import 'package:party_battle/tournament_flow.dart';

void main() {
  Deck loadDeck() =>
      Deck.fromJson(File('content/el/wordplay.json').readAsStringSync());

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: screen,
      ),
    );
  }

  Finder keyed(String key) => find.byKey(Key(key));

  Future<void> tapVisible(WidgetTester tester, Finder target) async {
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('Wordplay identity and wizard work at 200% text', (tester) async {
    final starts = <String>[];
    await open(
      tester,
      Lobby(
        deck: loadDeck(),
        onStart: (_, profile, _, _) => starts.add(profile),
      ),
    );
    expect(find.byType(GameGlyph), findsOneWidget);
    await tapVisible(tester, keyed('new-game'));
    expect(find.text('1 / 2'), findsOneWidget);
    await tapVisible(tester, keyed('continue'));
    expect(find.text('2 / 2'), findsOneWidget);
    await tapVisible(tester, keyed('play'));
    expect(starts, ['Standard']);
  });

  testWidgets('Tournament setup preserves selections at 200% text', (
    tester,
  ) async {
    final catalog = await tester.runAsync(Catalog.load);
    await open(tester, TournamentFlow(deck: loadDeck(), catalog: catalog!));
    expect(find.byType(TournamentArt), findsOneWidget);
    final next = keyed('tournament-next');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    const selected = ['Ten Seconds', 'Head Guess', 'Rapid Quiz'];
    for (final name in selected) {
      final tile = keyed('tournament-select-$name');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: tile, matching: find.byType(GameGlyph)),
        findsOneWidget,
      );
      await tapVisible(tester, tile);
    }
    await tapVisible(tester, next);
    expect(find.text('Κοινό προφίλ'), findsOneWidget);
    expect(find.byType(GameGlyph), findsNWidgets(3));
    await tapVisible(tester, keyed('tournament-exit'));
    expect(find.text('3 / 5 επιλεγμένα'), findsOneWidget);
    await tapVisible(tester, next);
    await tapVisible(tester, next);
    expect(keyed('tournament-team-0'), findsOneWidget);
    expect(next.hitTestable(), findsOneWidget);
  });
}
