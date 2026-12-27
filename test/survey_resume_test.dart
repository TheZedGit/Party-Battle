import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/words.dart';

import 'words_test.dart' show survey, tap;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Recovery requires exactly one eligible board ID per locked round',
    () async {
      final catalog = await Catalog.load();
      final deck = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final journal = Recovery(null, deck, catalog);
      final categories = {'Everyday Life', 'Food & Drinks', 'Sports'};
      final ids = catalog
          .draw('Popular Answer', 'Standard', categories: categories)
          .take(3)
          .map((card) => card['id'] as String)
          .toList();
      void save(List<String> lockedIds) {
        journal.save({
          'mode': 'single',
          'game': 'Popular Answer',
          'profile': 'Standard',
          'categories': categories.toList(),
          'players': [
            ['A1', 'A2'],
            ['B1', 'B2'],
          ],
          'teams': ['Team A', 'Team B'],
          'first': 0,
          'attempt': {
            'round': 3,
            'scores': [13, 14],
            'lockedSurveyIds': lockedIds,
          },
        });
      }

      save(ids);
      expect(journal.validate, returnsNormally);
      for (final invalid in [
        ids.take(2).toList(),
        [ids[0], ids[0], ids[2]],
        [ids[0], ids[1], 'not-in-the-eligible-pool'],
      ]) {
        save(invalid);
        expect(journal.validate, throwsFormatException);
      }
    },
  );

  for (final total in [4, 5]) {
    testWidgets('resumes fourth survey board from a pool of $total', (t) async {
      final cards = List.generate(
        total,
        (i) => survey()..addAll({'id': 'board-$i', 'question': 'Board $i'}),
      );
      RowData? saved;
      List<int>? result;
      Future<void> mount(List<RowData> draw, {RowData? resume}) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WordsGame(
                key: UniqueKey(),
                session: Session(
                  game: 'Popular Answer',
                  profile: 'Standard',
                  teams: const ['Team A', 'Team B'],
                  players: const [
                    ['A1', 'A2'],
                    ['B1', 'B2'],
                  ],
                  first: 0,
                  cards: draw,
                  resume: resume,
                  checkpoint: (data) => saved = data,
                  seen: (_) {},
                  finish: (scores) => result = scores,
                ),
              ),
            ),
          ),
        );
      }

      Future<void> start() async {
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }

      Future<void> answer(String value) async {
        await tap(t, 'Δόθηκε απάντηση');
        await t.enterText(find.byType(TextField), value);
        await tap(t, 'Έλεγχος');
      }

      Future<void> lock() async {
        await answer('Λέξη 0');
        await answer('Λέξη 0');
        await tap(t, 'Κλέψιμο');
        await answer('Λέξη 1');
        await tap(t, 'Κλείδωμα σκορ');
      }

      await mount(cards);
      for (var i = 0; i < 3; i++) {
        await start();
        await lock();
      }
      await start();
      await answer('Λέξη 0');

      expect(saved, {
        'round': 3,
        'scores': [13, 14],
        'lockedSurveyIds': ['board-0', 'board-1', 'board-2'],
      });
      // Catalog puts the fresh board first and the seen boards oldest-first.
      await mount([if (total == 5) cards[4], ...cards.take(4)], resume: saved);
      await start();
      expect(find.text('Board ${total == 5 ? 4 : 3}'), findsOneWidget);
      await lock();
      expect(result, [18, 18]);
    });
  }
}
