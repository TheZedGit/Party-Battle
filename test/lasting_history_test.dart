@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/recovery.dart';
import 'package:party_battle/save_store.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final words = File('content/el/wordplay.json').readAsStringSync();
  late Directory directory;
  late SaveStore store;
  late Deck deck;
  late Catalog catalog;
  late Recovery journal;

  /// The app is opened again, with nothing left in memory.
  Future<void> launch() async {
    store = await SaveStore.openAt(
      databaseFactoryFfi,
      path.join(directory.path, 'resume.sqlite'),
    );
    deck = Deck.fromJson(words);
    catalog = await Catalog.load();
    journal = await Recovery.open(store, deck, catalog);
  }

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('party_battle_seen_');
    await launch();
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('questions of a finished match stay away after a restart', () async {
    const categories = {'Everyday Life', 'Science', 'Sports'};
    final played = <Object?>{};
    for (var match = 0; match < 3; match++) {
      final cards = catalog
          .draw('Rapid Quiz', 'Standard', categories: categories)
          .take(15);
      final keys = {for (final card in cards) card['repeatKey']};
      expect(keys.intersection(played), isEmpty);
      played.addAll(keys);
      cards.forEach(catalog.mark);
      journal.clear();
      await store.close();
      await launch();
    }
    expect(catalog.history.keys.toSet(), played);
  });

  test('Wordplay targets are remembered too', () async {
    final game = MatchGame(deck, catalogCategories, 'Standard', first: 0)
      ..start(1);
    final target = game.current!.id;
    journal.clear();
    await store.close();
    await launch();
    expect(deck.history.keys, [target]);
  });

  test('a match opens even if the history cannot be read', () async {
    journal.save({'mode': 'single'});
    await store.close();
    final file = path.join(directory.path, 'resume.sqlite');
    final raw = await databaseFactoryFfi.openDatabase(file);
    await raw.execute('DROP TABLE seen_card');
    await raw.close();
    await launch();
    expect(journal.pending?['mode'], 'single');
    expect(journal.store, isNotNull);
    expect(journal.failed.value, isTrue);
  });

  test('a match saved by version 0.5 hands its history over', () async {
    await store.write({
      'version': 1,
      'pack': journal.pack,
      'wordHistory': {'w': 4},
      'catalogHistory': {'a': 0, 'b': 1},
    });
    await store.close();
    await launch();
    expect(catalog.history, isEmpty);
    journal.restoreHistory();
    await store.close();
    await launch();
    expect(deck.history, {'w': 4});
    expect(catalog.history, {'a': 0, 'b': 1});
  });
}
