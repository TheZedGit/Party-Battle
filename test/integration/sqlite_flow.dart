import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/save_store.dart';
import 'package:sqflite/sqflite.dart';

/// Same UI + disk scenario on desktop FFI and the mobile SQLite plugin.
/// Never open the player's real save slot.
Future<void> sqliteFlow(
  WidgetTester t,
  DatabaseFactory factory,
  Directory directory,
) async {
  final path = '${directory.path}/test-match.sqlite';
  late SaveStore storage;
  late Recovery journal;
  late Catalog bank;
  Future<void> launch() async {
    final deck = Deck.fromJson(
      (await t.runAsync(
        () => rootBundle.loadString('content/el/wordplay.json'),
      ))!,
    );
    bank = (await t.runAsync(Catalog.load))!;
    storage = (await t.runAsync(() => SaveStore.openAt(factory, path)))!;
    journal = (await t.runAsync(() => Recovery.open(storage, deck, bank)))!;
    await t.pumpWidget(
      PartyBattle(deck: deck, catalog: bank, recovery: journal),
    );
    await t.pumpAndSettle();
  }

  Future<void> flush() async {
    for (var n = 0; n < 100; n++) {
      await t.pump(const Duration(milliseconds: 20));
      if (!journal.saving.value) return;
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    fail('SQLite checkpoint did not settle');
  }

  Future<void> tap(Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await flush();
    await t.pumpAndSettle();
    expect(journal.failed.value, isFalse);
  }

  Future<void> key(String name) => tap(find.byKey(Key(name)));
  Future<void> press(String label) => tap(find.text(label));
  Future<void> close() async {
    await t.pumpWidget(const SizedBox());
    await t.runAsync(storage.close);
  }

  await launch();
  try {
    await key('Charades');
    await key('continue');
    await key('play');
    await press('Έτοιμος');
    await press('Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await press('Σωστό');
    await press('Κλείδωμα σκορ');
    final locked = journal.pending!['attempt'];
    expect(locked['turn'], 1);
    expect(locked['scores'], unorderedEquals([0, 2]));
    await press('Έτοιμος');
    await press('Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await press('Σωστό');
    expect(journal.pending!['attempt']['turn'], 1);
    await flush();
    await close();
    await launch();
    expect(journal.pending!['attempt'], locked);
    final played = bank.history;
    expect(played, hasLength(2));
    await key('resume-match');
    expect(find.text('Έτοιμος'), findsOneWidget);
    expect(find.text('Κλείδωμα σκορ'), findsNothing);
    await key('leave');
    await key('confirm-exit');
    await flush();
    expect(await t.runAsync(storage.read), isNull);
    // The match is over, but its cards are still known after a restart.
    await close();
    await launch();
    expect(journal.pending, isNull);
    expect(bank.history, played);
  } finally {
    await close();
  }
}
