import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final profile in ['Casual', 'Standard', 'Competitive']) {
    test('Two four-round survey games use fresh boards in $profile', () async {
      final catalog = await Catalog.load();
      const game = 'Popular Answer';
      const filters = ContentFilters(
        origin: ContentOrigin.international,
        period: ContentPeriod.years2010,
      );
      final seen = <String>{};
      for (var round = 0; round < 8; round++) {
        final card = catalog.draw(game, profile, filters: filters).first;
        expect(seen.add(card['id'] as String), isTrue, reason: 'round $round');
        expect(card['profile'], profile);
        catalog.mark(card);
      }
    });

    test('Small decks cover every category in $profile', () async {
      final catalog = await Catalog.load();
      for (final entry in {
        'Ten Seconds': 120,
        'Charades': 146,
        'Word Rush': 52,
      }.entries) {
        final cards = catalog.draw(
          entry.key,
          profile,
          categories: catalogCategoryOptions,
        );
        expect(
          cards.length,
          greaterThanOrEqualTo(entry.value),
          reason: entry.key,
        );
        for (final category in catalogCategoryOptions) {
          expect(
            cards.where((c) => c['category'] == category).length,
            greaterThanOrEqualTo(entry.key == 'Word Rush' ? 4 : 8),
            reason: '${entry.key} $category',
          );
        }
      }
    });
  }
}
