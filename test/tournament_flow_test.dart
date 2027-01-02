import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/tournament.dart';
import 'package:party_battle/tournament_flow.dart';

void main() {
  for (final finale in ['Rapid Quiz', 'Popular Answer']) {
    testWidgets('Wizard preserves order and completes with $finale', (
      tester,
    ) async {
      final catalog = await tester.runAsync(Catalog.load);
      final deck = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TournamentFlow(deck: deck, catalog: catalog!),
        ),
      );

      Finder keyed(String key) => find.byKey(Key(key));
      Future<void> tap(String key) async {
        final target = keyed(key);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final selected = ['Ten Seconds', 'Head Guess', finale];
      expect(
        tester.widget<FilledButton>(keyed('tournament-next')).onPressed,
        isNull,
      );
      for (final game in selected) {
        await tap('tournament-select-$game');
      }
      await tap('tournament-next');
      await tap('tournament-next');
      await tap('tournament-team-0-symbol-▲');
      await tap('tournament-next');
      final confirmExit = keyed('tournament-confirm-exit');
      await tap('tournament-exit');
      expect(confirmExit, findsOneWidget);
      await tester.tap(find.text('Συνέχεια τουρνουά'));
      await tester.pumpAndSettle();
      final asymmetry = keyed('tournament-contract-asymmetry');
      void expectOptInNote(int team) {
        final toggle = tester.widget<SwitchListTile>(
          keyed('tournament-contract-$team'),
        );
        final name = (toggle.title as Text).data;
        expect(
          tester.widget<Text>(asymmetry).data,
          'Μόνο η ομάδα «$name» διεκδικεί Power Card για το επόμενο παιχνίδι. '
          'Η αποτυχία στο Contract δεν έχει ποινή.',
        );
      }

      expect(asymmetry, findsNothing);
      await tap('tournament-contract-0');
      expectOptInNote(0);
      await tap('tournament-contract-1');
      expect(asymmetry, findsNothing);
      await tap('tournament-contract-0');
      expectOptInNote(1);
      await tap('tournament-contract-1');
      expect(asymmetry, findsNothing);
      await tap('tournament-contract-0');
      for (var index = 0; index < selected.length; index++) {
        if (index == 2) {
          expect(keyed('tournament-contract-0'), findsNothing);
          expect(asymmetry, findsNothing);
        }
        await tap('tournament-next');
        final table = tester.widget<SessionTable>(find.byType(SessionTable));
        final scope = tester.widget<TournamentScope>(
          find.byType(TournamentScope),
        );
        expect(table.session.game, selected[index]);
        if (index == 0) {
          expect(scope.tournament.contracts, [true, false]);
          scope.tournament.settle(0, 0, 1);
          scope.tournament.settle(1, 0, 1);
        }
        if (index == 1) expect(scope.tournament.cards, [true, false]);
        if (index == 2) {
          expect(scope.tournament.cards, [false, false]);
          if (finale == 'Popular Answer') {
            expect(table.session.cards.length, greaterThanOrEqualTo(8));
            expect(find.text('Έναρξη'), findsOneWidget);
          }
        }
        table.session.finish([index == 0 ? 1 : 0, index == 1 ? 1 : 0]);
        await tester.pumpAndSettle();
        await tap('tournament-next');
      }
      expect(find.text('Κοινή νίκη!'), findsOneWidget);
      await tap('tournament-next');
      expect(
        tester.widget<FilledButton>(keyed('tournament-next')).onPressed,
        isNull,
      );
      for (final game in selected) {
        await tap('tournament-select-$game');
      }
      await tap('tournament-next');
      await tap('tournament-next');
      expect(
        tester.widget<ChoiceChip>(keyed('tournament-team-0-symbol-★')).selected,
        isTrue,
        reason: 'a new tournament starts from the default symbols',
      );
    });
  }
}
