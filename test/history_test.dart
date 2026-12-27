import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/session.dart';

String repeatKey(RowData card) => card['repeatKey'] as String;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (game, unrelated) in [
    ('Rapid Quiz', 'Rank It'),
    ('Rank It', 'Rapid Quiz'),
  ]) {
    test('$game shares reveal history across profiles', () async {
      final catalog = await Catalog.load();
      const originalProfile = 'Casual';
      const nextProfile = 'Standard';
      final original = catalog.draw(game, originalProfile)
        ..sort((a, b) => repeatKey(a).compareTo(repeatKey(b)));
      final next = catalog.draw(game, nextProfile);
      final nextByKey = {for (final card in next) repeatKey(card): card};
      final unrelatedBefore = catalog.draw(unrelated, nextProfile);
      final marked = original.take(3).toList();
      final markedKeys = marked.map(repeatKey).toList();
      final unseenKeys = nextByKey.keys.toSet().difference(markedKeys.toSet());

      expect(catalog.fresh(game, nextProfile), next.length);
      expect(catalog.ready(game, nextProfile, freshOnly: true), isTrue);
      for (final card in marked) {
        final variant = nextByKey[repeatKey(card)];
        expect(variant, isNotNull);
        expect(variant!['id'], isNot(card['id']));
        catalog.mark(card);
      }

      expect(catalog.count(game, nextProfile), next.length);
      expect(catalog.fresh(game, nextProfile), unseenKeys.length);
      expect(catalog.ready(game, nextProfile, freshOnly: true), isTrue);
      expect(catalog.ready(game, nextProfile), isTrue);

      final drawn = catalog.draw(game, nextProfile);
      expect(
        drawn.take(unseenKeys.length).map(repeatKey),
        unorderedEquals(unseenKeys),
      );
      expect(drawn.skip(unseenKeys.length).map(repeatKey), markedKeys);

      catalog.mark(drawn[unseenKeys.length]);
      expect(catalog.fresh(game, nextProfile), unseenKeys.length);
      expect(
        catalog.draw(game, nextProfile).skip(unseenKeys.length).map(repeatKey),
        [...markedKeys.skip(1), markedKeys.first],
      );

      expect(catalog.fresh(unrelated, nextProfile), unrelatedBefore.length);
      expect(catalog.ready(unrelated, nextProfile, freshOnly: true), isTrue);
      expect(
        catalog.draw(unrelated, nextProfile).map(repeatKey),
        unorderedEquals(unrelatedBefore.map(repeatKey)),
      );
      for (final row in next) {
        catalog.mark(row);
      }
      expect(catalog.ready(game, nextProfile, freshOnly: true), isFalse);
      expect(catalog.ready(game, nextProfile), isTrue);
    });
  }

  group('Wordplay asset validation', () {
    late RowData pack;
    late List<dynamic> cards;
    late RowData card;
    late List<dynamic> bans;

    setUp(() async {
      final asset = await rootBundle.loadString('content/el/wordplay.json');
      expect(() => Deck.fromJson(asset), returnsNormally);
      pack = jsonDecode(asset) as RowData;
      cards = pack['cards'] as List;
      card = cards.first as RowData;
      bans = card['profiles']['Standard'] as List;
    });

    void expectInvalid() {
      expect(() => Deck.fromJson(jsonEncode(pack)), throwsFormatException);
    }

    test('rejects a repeated ban after normalizing case and spaces', () {
      bans[1] = ' ${(bans.first as String).toUpperCase()} ';
      expectInvalid();
    });

    test('rejects a missing ban', () {
      bans.removeLast();
      expectInvalid();
    });

    test('rejects the target as a ban', () {
      bans[0] = ' ${(card['target'] as String).toUpperCase()} ';
      expectInvalid();
    });

    test('rejects a blank target', () {
      card['target'] = ' ';
      expectInvalid();
    });

    test('rejects a pack with no targets', () {
      cards.clear();
      expectInvalid();
    });
  });
}
