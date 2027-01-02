import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/round_rules.dart';
import 'package:party_battle/recovery.dart';

void main() {
  for (final entry in const {
    'Wordplay': 4,
    'Rapid Quiz': 15,
    'Rank It': 8,
    'Head Guess': 4,
    'Charades': 6,
    'Ten Seconds': 8,
    'Word Rush': 4,
    'Popular Answer': 4,
  }.entries) {
    final game = entry.key;
    testWidgets('$game • gallery → lobby → all rounds → result → gallery', (
      t,
    ) async {
      final deck = Deck.fromJson(
        (await t.runAsync(
          () => rootBundle.loadString('content/el/wordplay.json'),
        ))!,
      );
      final bank = (await t.runAsync(Catalog.load))!;
      final recovery = Recovery(null, deck, bank);
      final surveys =
          jsonDecode(
                (await t.runAsync(
                  () => rootBundle.loadString('content/el/survey.json'),
                ))!,
              )['cards']
              as List;
      await t.pumpWidget(
        PartyBattle(deck: deck, catalog: bank, recovery: recovery),
      );
      Future<void> tap(Finder f, {bool settle = false}) async {
        expect(f, findsOneWidget);
        await t.ensureVisible(f);
        await t.pump();
        await t.tap(f);
        if (settle) {
          await t.pumpAndSettle();
        } else {
          await t.pump();
        }
      }

      Future<void> key(String name) => tap(find.byKey(Key(name)), settle: true);
      Future<void> press(String label) => tap(find.text(label));
      Future<void> wait(int seconds) => t.pump(Duration(seconds: seconds));
      if (game == 'Rapid Quiz') {
        await tap(find.text('Πώς παίζεται'), settle: true);
        await tap(
          find.widgetWithText(ExpansionTile, 'Rapid Quiz'),
          settle: true,
        );
        expect(
          find.textContaining('Η επόμενη ερώτηση της ίδιας σειράς'),
          findsOneWidget,
        );
        await tap(find.text('Κατάλαβα'), settle: true);
      }
      await key(game);
      if (game == 'Wordplay') await key('new-game');
      await key('continue');
      if (game == 'Rapid Quiz') {
        await tap(find.text('Κανόνες πριν την έναρξη'), settle: true);
        expect(
          find.textContaining('δηλώνουν ετοιμότητα και οι δύο ομάδες'),
          findsOneWidget,
        );
        await press('Κατάλαβα');
      }
      await key('play');
      expect(recovery.pending!['game'], game);
      final quiz = game == 'Rapid Quiz' || game == 'Rank It';
      for (var i = 0; i < entry.value; i++) {
        final rapidContinuation = game == 'Rapid Quiz' && i < 12 && i % 3 != 0;
        if (game == 'Rapid Quiz' && i >= 12) {
          await press('Έτοιμη ομάδα · ★ Αστέρια');
          await press('Έτοιμη ομάδα · ◆ Κεραυνοί');
        } else if (game != 'Word Rush' &&
            game != 'Popular Answer' &&
            game != 'Rapid Quiz') {
          await press(quiz ? 'Έτοιμοι' : 'Έτοιμος');
        }
        if (rapidContinuation) expect(find.text('Έναρξη'), findsNothing);
        if (game == 'Word Rush') {
          await press('Έτοιμη ομάδα · ★ Αστέρια');
          await press('Έτοιμη ομάδα · ◆ Κεραυνοί');
        }
        if (!rapidContinuation) {
          await press('Έναρξη');
          await wait(3);
        }
        switch (game) {
          case 'Wordplay':
            await press('Σωστό');
            await press('Πάσο');
            await wait(60);
          case 'Head Guess':
            await press('Σωστό');
            await press('Παράβαση');
            await wait(90);
          case 'Charades':
            await wait(15);
            await press('Σωστό');
          case 'Ten Seconds':
            await press('Έναρξη 10″');
            await press('Τρεις σωστές');
          case 'Word Rush':
            for (var k = 0; k < 10; k++) {
              await press(k < 2 ? 'Σωστό' : 'Πάσο');
            }
          case 'Popular Answer':
            final board = surveys.singleWhere(
              (card) =>
                  find.text(card['question'] as String).evaluate().isNotEmpty,
            );
            await press('Δόθηκε απάντηση');
            await t.enterText(
              find.byType(TextField),
              board['rows'][0]['label'] as String,
            );
            await press('Έλεγχος');
            await wait(20);
            await press('Κλέψιμο');
            await wait(20);
          case 'Rapid Quiz':
            if (i < 12) {
              await press('Χρόνος 10″');
              await press('Απάντησαν');
              await press('Σωστό');
            } else {
              await wait(10);
            }
          case 'Rank It':
            if (i.isEven) {
              await press('Υποβολή');
            } else {
              await wait(rankItSeconds(i));
            }
        }
        await press(quiz ? 'Κλείδωμα' : 'Κλείδωμα σκορ');
        if (i + 1 < entry.value) {
          final checkpoint = recovery.pending!['attempt'];
          expect(
            checkpoint[quiz
                ? 'index'
                : game == 'Word Rush' || game == 'Popular Answer'
                ? 'round'
                : 'turn'],
            i + 1,
          );
          expect(checkpoint['scores'], hasLength(2));
        }
      }
      expect(recovery.pending, isNull);
      expect(find.text('Ισοπαλία!'), findsOneWidget);
      final score = const {
        'Wordplay': 4,
        'Rapid Quiz': 12,
        'Rank It': 0,
        'Head Guess': 4,
        'Charades': 6,
        'Ten Seconds': 8,
        'Word Rush': 4,
        'Popular Answer': 10,
      }[game]!;
      expect(find.text('$score'), findsNWidgets(2));
      await press(game == 'Wordplay' ? 'Νέα παρτίδα' : 'Επιλογή παιχνιδιού');
      await t.pumpAndSettle();
      expect(find.byKey(Key(game)), findsOneWidget);
    });
  }
}
