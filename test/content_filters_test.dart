import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/lobby.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/tournament_flow.dart';

Deck loadDeck() =>
    Deck.fromJson(File('content/el/wordplay.json').readAsStringSync());

class FilterAssets extends CachingAssetBundle {
  static const path = 'content/el/filter-test.json';

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        path: [
          {'asset': path},
        ],
      })!;
    }
    if (key != path) throw StateError('Unexpected asset: $key');

    final rows = <Map<String, dynamic>>[];
    void add(
      String game,
      String category,
      String field,
      String value,
      int count, {
      String period = 'Timeless',
    }) {
      for (var index = 0; index < count; index++) {
        rows.add({
          'id': 'test-${rows.length}',
          'game': game,
          'category': category,
          'origin': 'Universal',
          'period': period,
          field: value,
        });
      }
    }

    for (final category in {...catalogCategories, 'Science'}) {
      for (final variant in ['Classic', 'Plot Twist', 'Modifier']) {
        add('Charades', category, 'variant', variant, 2);
      }
    }
    for (final (level, count) in [('Easy', 12), ('Medium', 7), ('Hard', 4)]) {
      add('Rapid Quiz', 'Sports', 'level', level, count, period: '2000s');
    }
    for (final level in ['Easy', 'Medium', 'Hard', 'Expert']) {
      add('Rank It', 'Sports', 'level', level, 2, period: '2000s');
    }
    return ByteData.sublistView(utf8.encode(jsonEncode({'cards': rows})));
  }
}

Future<Catalog> loadFixture() => Catalog.load(bundle: FilterAssets());

void main() {
  test('Origin includes universal cards and period matches explicitly', () {
    const greek = ContentFilters(origin: ContentOrigin.greek);
    expect(greek.includes('Universal', 'Timeless'), isTrue);
    expect(greek.includes('Greek', '2020s'), isTrue);
    expect(greek.includes('International', '2020s'), isFalse);
    const international = ContentFilters(origin: ContentOrigin.international);
    expect(international.includes('Universal', '2000s'), isTrue);
    expect(international.includes('Greek', '2000s'), isFalse);

    const decade = ContentFilters(period: ContentPeriod.years2000);
    expect(decade.includes('International', '2000s'), isTrue);
    expect(decade.includes('Universal', 'Timeless'), isFalse);
    expect(ContentFilters.restore(decade.snapshot()).period, decade.period);
    expect(ContentFilters.restore({}).period, ContentPeriod.mixed);
  });

  test(
    'Draws, fresh counts, and readiness use the same filtered pool',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final catalog = await loadFixture();
      final deck = loadDeck();
      const decade = ContentFilters(period: ContentPeriod.years2000);
      expect(deck.available(catalogCategories, filters: decade), 0);
      expect(
        () => MatchGame(deck, catalogCategories, 'Standard', filters: decade),
        throwsArgumentError,
      );
      expect(catalog.ready('Charades', 'Standard', filters: decade), isFalse);
      final rows = catalog.draw('Rapid Quiz', 'Standard', filters: decade);
      expect(rows, isNotEmpty);
      expect(rows.every((row) => row['period'] == '2000s'), isTrue);
      expect(
        catalog.fresh('Rapid Quiz', 'Standard', filters: decade),
        rows.length,
      );
      catalog.mark(rows.first);
      expect(
        catalog.fresh('Rapid Quiz', 'Standard', filters: decade),
        rows.length - 1,
      );
      expect(
        catalog.draw('Rapid Quiz', 'Standard', filters: decade).last,
        rows.first,
      );
    },
  );

  test(
    'Recovery validates the saved filters before reopening a game',
    () async {
      final catalog = await loadFixture();
      final journal = Recovery(null, loadDeck(), catalog);
      final state = {
        'mode': 'single',
        'game': 'Rapid Quiz',
        'profile': 'Standard',
        'categories': catalogCategories.toList(),
        'players': [
          ['A1', 'A2'],
          ['B1', 'B2'],
        ],
        'teams': ['A', 'B'],
        'first': 0,
      };
      journal.save({
        ...state,
        ...const ContentFilters(period: ContentPeriod.years2000).snapshot(),
      });
      expect(journal.validate, returnsNormally);
      journal.save({
        ...state,
        ...const ContentFilters(period: ContentPeriod.timeless).snapshot(),
      });
      expect(journal.validate, throwsFormatException);
    },
  );

  testWidgets('Single-game setup applies category and period together', (
    tester,
  ) async {
    final catalog = (await tester.runAsync(loadFixture))!;
    final deck = loadDeck();
    ContentFilters? startedFilters;
    Set<String>? startedCategories;
    await tester.pumpWidget(
      MaterialApp(
        home: Lobby(
          deck: deck,
          info: games.singleWhere((game) => game.title == 'Charades'),
          catalog: catalog,
          onFilteredStart: (categories, _, _, _, filters) {
            startedCategories = categories;
            startedFilters = filters;
          },
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final next = find.byKey(const Key('continue'));
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tap(find.text('Αθλητισμός'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tap(find.text('Επιστήμη'));
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);

    await tap(find.byKey(const Key('content-period')));
    await tap(find.text('2000s').last);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    expect(find.text('0 κάρτες  ·  0 νέες'), findsOneWidget);

    await tap(find.byKey(const Key('content-period')));
    await tap(find.text('Timeless').last);
    await tap(find.byKey(const Key('content-origin')));
    await tap(find.text('Ελληνικό').last);
    await tap(next);
    await tap(find.byKey(const Key('play')));
    expect(startedFilters?.period, ContentPeriod.timeless);
    expect(startedFilters?.origin, ContentOrigin.greek);
    expect(startedCategories, {'Everyday Life', 'Food & Drinks', 'Science'});
  });

  testWidgets('Shared tournament period blocks games without matching cards', (
    tester,
  ) async {
    final catalog = (await tester.runAsync(loadFixture))!;
    await tester.pumpWidget(
      MaterialApp(
        home: TournamentFlow(deck: loadDeck(), catalog: catalog),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    for (final game in ['Charades', 'Rapid Quiz', 'Rank It']) {
      await tap(find.byKey(Key('tournament-select-$game')));
    }
    final next = find.byKey(const Key('tournament-next'));
    await tap(next);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tap(find.byKey(const Key('content-period')));
    await tap(find.text('2000s').last);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tap(find.byKey(const Key('content-period')));
    await tap(find.text('Mixed').last);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
  });
}
