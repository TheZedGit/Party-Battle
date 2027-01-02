import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import '../../tool/balance_report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  late Deck deck;
  setUpAll(() async {
    catalog = await Catalog.load();
    deck = Deck.fromJson(
      await rootBundle.loadString('content/el/wordplay.json'),
    );
  });

  test(
    'Every category selection offers a playable tournament and honest survey availability',
    () {
      final sets = selections(catalogCategoryOptions.toList()).toList();
      expect(sets, hasLength(182));
      for (final profile in catalogProfiles) {
        for (final pick in sets) {
          final categories = pick.toSet();
          expect(deck.available(categories), greaterThanOrEqualTo(36));
          for (final name in titles.where((g) => g != 'Wordplay')) {
            final ready = catalog.ready(name, profile, categories: categories);
            if (name == 'Popular Answer') {
              expect(
                ready,
                catalog.count(name, profile, categories: categories) >= 4,
              );
              if (!categories.contains('Food & Drinks') &&
                  !categories.contains('Everyday Life'))
                expect(ready, isFalse);
            } else {
              expect(ready, isTrue, reason: '$profile $name $categories');
            }
          }
        }
      }
    },
  );

  for (final profile in catalogProfiles) {
    test('Exhaust every catalog pool, then replay oldest cards in $profile', () {
      for (final name in titles.where((g) => g != 'Wordplay')) {
        catalog.restoreHistory({});
        final pool = catalog.draw(name, profile);
        final length = pool.length;
        String key(Map<String, dynamic> row) =>
            (row['repeatKey'] ?? row['id']) as String;
        expect(pool.map(key).toSet(), hasLength(length));
        // Reveal a prefix, draw again as a later game, and consume all unseen keys.
        final cut = length ~/ 2;
        pool.take(cut).forEach(catalog.mark);
        final next = catalog.draw(name, profile);
        if (name == 'Rank It') {
          // A match moves cards to keep topics apart, so only the promise for
          // every level holds: nothing repeats while an unseen card is left.
          final unseen = pool.skip(cut).map(key).toSet();
          expect(next.map(key), unorderedEquals(pool.map(key)));
          for (final level in ['Easy', 'Medium', 'Hard', 'Expert']) {
            bool here(Map<String, dynamic> row) => row['level'] == level;
            final left = pool.skip(cut).where(here).length;
            expect(
              next.where(here).take(2).map(key).where(unseen.contains),
              hasLength(left > 2 ? 2 : left),
              reason: level,
            );
          }
          pool.skip(cut).forEach(catalog.mark);
          expect(catalog.fresh(name, profile), 0);
          expect(catalog.ready(name, profile, freshOnly: true), isFalse);
          expect(catalog.ready(name, profile), isTrue);
          continue;
        }
        // The older half of the repeats is mixed, the rest keeps its order.
        void expectOldestFirst(List<String> repeats, List<String> played) {
          final half = played.length ~/ 2;
          expect(repeats.take(half), unorderedEquals(played.take(half)));
          expect(repeats.skip(half), orderedEquals(played.skip(half)));
        }

        expectOldestFirst(
          next.skip(length - cut).map(key).toList(),
          pool.take(cut).map(key).toList(),
        );
        expect(
          next.take(length - cut).map(key),
          unorderedEquals(pool.skip(cut).map(key)),
        );
        next.take(length - cut).forEach(catalog.mark);
        expect(catalog.fresh(name, profile), 0);
        expect(catalog.ready(name, profile, freshOnly: true), isFalse);
        expect(catalog.ready(name, profile), isTrue);
        expectOldestFirst(catalog.draw(name, profile).map(key).toList(), [
          ...pool.take(cut).map(key),
          ...next.take(length - cut).map(key),
        ]);
      }
    });

    test(
      'Wordplay keeps reveal history through profile and level changes from $profile',
      () {
        deck.restoreHistory({});
        final ids = <String>[];
        final count = deck.available(catalogCategories);
        for (final difficulty in [profile, ...catalogProfiles]) {
          final game = MatchGame(deck, catalogCategories, difficulty, first: 0);
          for (var turn = 0; turn < 4; turn++) {
            game.start(turn % 3 + 1);
            for (var i = 0; i < 9; i++) {
              ids.add(game.current!.id);
              if (i < 8) game.mark(Outcome.correct);
            }
            game.tick(60);
            game.confirm();
          }
          expect(game.finished, isTrue);
        }
        expect(ids.length, greaterThan(count));
        expect(ids.take(count).toSet(), hasLength(count));
        // At least half of the cards pass before one of them returns.
        for (var i = count; i < ids.length; i++) {
          expect(ids.sublist(i - count ~/ 2, i), isNot(contains(ids[i])));
        }
      },
    );
  }
}
