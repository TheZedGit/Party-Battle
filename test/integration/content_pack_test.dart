import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Quiz deals knowledge and different arithmetic patterns before reusing them',
    () async {
      final catalog = await Catalog.load();
      for (final profile in catalogProfiles) {
        final cards = catalog.draw('Rapid Quiz', profile);
        for (final level in ['Easy', 'Medium', 'Hard']) {
          final pool = cards.where((r) => r['level'] == level).toList();
          final patterns = pool
              .map((r) => r['pattern'] ?? r['repeatKey'])
              .toList();
          final numeric = patterns.where((p) => p != 'knowledge').toList();
          var knowledgeRemaining = patterns.length - numeric.length;
          var numericRemaining = numeric.length;
          expect(knowledgeRemaining, greaterThan(1));
          expect(numericRemaining, greaterThan(1));
          for (final (index, pattern) in patterns.indexed) {
            if (knowledgeRemaining > 0 && numericRemaining > 0) {
              expect(
                pattern == 'knowledge',
                index % 3 != 2,
                reason: '$profile $level',
              );
            }
            if (pattern == 'knowledge') {
              knowledgeRemaining--;
            } else {
              numericRemaining--;
            }
          }
          final remaining = [...numeric];
          for (var start = 0; start < numeric.length;) {
            final available = remaining.toSet();
            expect(
              numeric.skip(start).take(available.length),
              unorderedEquals(available),
            );
            remaining.removeRange(0, available.length);
            start += available.length;
          }
        }
      }
    },
  );
  test('A Popular Answer match never asks about one topic twice', () async {
    for (var run = 0; run < 20; run++) {
      final catalog = await Catalog.load();
      for (final profile in catalogProfiles) {
        // The second match still has unseen boards of other topics.
        for (var match = 0; match < 2; match++) {
          final cards = catalog.draw(
            'Popular Answer',
            profile,
            categories: {'Everyday Life', 'Gaming', 'Sports'},
          );
          final board = cards.take(4).toList();
          expect(board.map((c) => c['topic']).toSet(), hasLength(4));
          // What people like gives away what they dislike. Only Competitive
          // has too few subjects to keep the two kinds of music apart.
          final subjects = board.map(
            (c) => (c['id'] as String)
                .replaceFirst(RegExp(r'-(wo)?men$'), '')
                .replaceFirst(RegExp(r'-no$'), ''),
          );
          expect(
            subjects.toSet(),
            hasLength(profile == 'Competitive' ? 3 : 4),
            reason: '$subjects',
          );
          board.forEach(catalog.mark);
        }
      }
    }
  });
  test(
    'App reads every generated category triple with actual profile constraints',
    () async {
      final catalog = await Catalog.load();
      final deck = Deck.fromJson(
        await rootBundle.loadString('content/el/wordplay.json'),
      );
      final all = catalogCategoryOptions.toList();
      expect(deck.categories, unorderedEquals(all));
      var checked = 0;
      for (final p in catalogProfiles) {
        for (var i = 0; i < 6; i++)
          for (var j = i + 1; j < 7; j++)
            for (var k = j + 1; k < 8; k++) {
              final selected = {all[i], all[j], all[k]};
              expect(deck.available(selected), 72);
              for (final game in [
                'Rapid Quiz',
                'Rank It',
                'Charades',
                'Word Rush',
                'Head Guess',
                'Ten Seconds',
              ]) {
                expect(
                  catalog.ready(game, p, categories: selected),
                  isTrue,
                  reason: '$game $p $selected',
                );
              }
              for (final era in ContentPeriod.values.skip(2)) {
                // Rank It facts belong to no decade.
                for (final (game, ready) in [
                  ('Rapid Quiz', true),
                  ('Rank It', false),
                ]) {
                  expect(
                    catalog.ready(
                      game,
                      p,
                      categories: selected,
                      filters: ContentFilters(period: era),
                    ),
                    ready,
                    reason: '$game $p $era $selected',
                  );
                }
              }
              checked++;
            }
      }
      expect(checked, 168);
    },
  );
  test(
    'Period, setting and reveal history match the real release candidate',
    () async {
      final catalog = await Catalog.load();
      for (final scope in [ContentOrigin.greek, ContentOrigin.international]) {
        final filters = ContentFilters(
          period: ContentPeriod.years2000,
          origin: scope,
        );
        final selection = {'Gaming', 'Science', 'Animals & Nature'};
        final rows = catalog.draw(
          'Rapid Quiz',
          'Standard',
          categories: selection,
          filters: filters,
        );
        expect(rows, hasLength(33));
        expect(
          rows.any((r) => r['origin'].toString().toLowerCase() == scope.name),
          isTrue,
        );
        for (final row in rows) {
          expect(row['period'], '2000s');
          expect(selection, contains(row['category']));
          expect([
            scope.name,
            'universal',
          ], contains(row['origin'].toString().toLowerCase()));
        }
        catalog.mark(rows.first);
        expect(
          catalog
              .draw(
                'Rapid Quiz',
                'Casual',
                categories: selection,
                filters: filters,
              )
              .last['repeatKey'],
          rows.first['repeatKey'],
        );
        expect(
          catalog.ready('Charades', 'Standard', filters: filters),
          isFalse,
        );
      }
    },
  );
}
