import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'real bundles cover all profiles, no unsourced surveys, fresh before repeats',
    () async {
      final bank = await Catalog.load();
      for (final p in ['Casual', 'Standard', 'Competitive']) {
        for (final entry in {
          'Rapid Quiz': 188,
          'Rank It': 56,
          'Head Guess': 72,
          'Ten Seconds': 20,
          'Charades': 31,
          'Word Rush': 10,
          'Popular Answer': 0,
        }.entries) {
          final cards = bank.draw(entry.key, p);
          expect(cards.length, entry.value, reason: '${entry.key} $p');
          expect(bank.ready(entry.key, p), entry.value > 0);
          if (cards.isNotEmpty) {
            bank.mark(cards.first);
            expect(bank.draw(entry.key, p).last['id'], cards.first['id']);
          }
        }
      }
    },
  );
  testWidgets('all playable games reach a table and can exit; survey locked', (
    t,
  ) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final deck = Deck.fromJson(
      (await t.runAsync(
        () => rootBundle.loadString('content/el/wordplay.json'),
      ))!,
    );
    final bank = (await t.runAsync(() => Catalog.load()))!;
    await t.pumpWidget(PartyBattle(deck: deck, catalog: bank));
    Future<void> tap(String id) async {
      final f = find.byKey(Key(id));
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('Popular Answer');
    expect(find.byKey(const Key('continue')), findsNothing);
    for (final game in [
      'Head Guess',
      'Rapid Quiz',
      'Rank It',
      'Charades',
      'Word Rush',
      'Ten Seconds',
    ]) {
      await tap(game);
      await tap('continue');
      await tap('play');
      expect(find.byKey(const Key('leave')), findsOneWidget);
      await tap('leave');
      await tap('confirm-exit');
      expect(find.byKey(Key(game)), findsOneWidget);
    }
    await tap('Wordplay');
    expect(find.byKey(const Key('new-game')), findsOneWidget);
  });
}
