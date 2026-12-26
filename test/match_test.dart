import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/game.dart';

void main() {
  testWidgets(
    'four turns, privacy, countdown, penalty, review, final and replay',
    (t) async {
      t.view.physicalSize = const Size(375, 667);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final deck = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final game = MatchGame(deck, deck.categories.take(3).toSet(), 'Standard');
      bool done = false;
      await t.pumpWidget(
        MaterialApp(
          home: TableGame(
            game: game,
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α', 'Β'],
              ['Γ', 'Δ'],
            ],
            onExit: () {
              done = true;
            },
          ),
        ),
      );
      Future<void> tap(String label) async {
        final f = find.text(label);
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pump();
      }

      for (int i = 0; i < 4; i++) {
        expect(game.current, isNull);
        await tap('Έτοιμος');
        await t.tap(find.text('Έναρξη'));
        await t.tap(find.text('Έναρξη'));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        expect(game.current, isNull);
        await t.pump(const Duration(seconds: 1));
        expect(find.text(game.current!.target), findsOneWidget);
        await t.tap(find.text('Σωστό'));
        await t.tap(find.text('Σωστό'));
        await t.pump();
        expect(game.points, 2);
        for (int j = 0; j < 3; j++) {
          await t.tap(find.text(j < 2 ? 'Πάσο' : 'Πάσο −3″'));
          await t.pump();
        }
        expect(game.remaining, 57);
        await t.pump(const Duration(seconds: 57));
        await t.pumpAndSettle();
        expect(find.text('Ανασκόπηση'), findsOneWidget);
        await tap('Κλείδωμα σκορ');
        await t.pumpAndSettle();
      }
      expect(game.scores, [4, 4]);
      expect(find.text('Ισοπαλία!'), findsOneWidget);
      await tap('Νέα παρτίδα');
      expect(done, true);
    },
  );
}
