import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/save_store.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late String filename;
  late DateTime now;
  late SaveStore store;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('party_battle_save_');
    filename = path.join(directory.path, 'resume.sqlite');
    now = DateTime.utc(2026, 12, 26);
    store = await SaveStore.openAt(
      databaseFactoryFfi,
      filename,
      now: () => now,
    );
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test(
    'copies nested input immediately and persists only the latest slot',
    () async {
      await store.write({'version': 1, 'score': 1});
      final scores = [2];
      final write = store.write({'version': 1, 'scores': scores});
      scores.add(3);
      await write;
      await store.close();
      store = await SaveStore.openAt(
        databaseFactoryFfi,
        filename,
        now: () => now,
      );
      expect(await store.read(), {
        'version': 1,
        'scores': [2],
      });
    },
  );

  test('queues reads and clear in invocation order', () async {
    final write = store.write({'version': 1, 'score': 7});
    final before = store.read();
    final clear = store.clear();
    final after = store.read();
    await write;
    expect(await before, {'version': 1, 'score': 7});
    await clear;
    expect(await after, isNull);
  });

  test('invalid writes leave the previous slot intact', () async {
    await store.write({'version': 1});
    await expectLater(store.write({'version': 1.0}), throwsArgumentError);
    await expectLater(
      store.write({'version': 1, 'invalid': Object()}),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );
    expect(await store.read(), {'version': 1});
  });

  test('expires at 24 hours and permanently removes future saves', () async {
    await store.write({'version': 1});
    now = now.add(const Duration(hours: 24) - const Duration(milliseconds: 1));
    expect(await store.read(), isNotNull);
    now = now.add(const Duration(milliseconds: 1));
    expect(await store.read(), isNull);

    await store.write({'version': 1});
    now = now.subtract(const Duration(milliseconds: 1));
    expect(await store.read(), isNull);
    now = now.add(const Duration(milliseconds: 1));
    expect(await store.read(), isNull);
  });

  test('remembers the cards of every deck for thirty days', () async {
    await store.write({'version': 1});
    await store.addHistory('catalog', {'a': 0, 'b': 1});
    await store.addHistory('wordplay', {'a': 1});
    now = now.add(const Duration(days: 20));
    await store.addHistory('catalog', {'a': 2, 'c': 3});
    await store.clear();
    await store.close();
    store = await SaveStore.openAt(
      databaseFactoryFfi,
      filename,
      now: () => now,
    );
    expect(await store.readHistory(), {
      'catalog': {'a': 2, 'b': 1, 'c': 3},
      'wordplay': {'a': 1},
    });
    now = now.add(const Duration(days: 10));
    expect(await store.readHistory(), {
      'catalog': {'a': 2, 'c': 3},
    });
  });

  test('keeps the saved match of a version without card history', () async {
    await store.write({'version': 1, 'score': 7});
    await store.close();
    final old = await databaseFactoryFfi.openDatabase(filename);
    await old.execute('DROP TABLE seen_card');
    await old.setVersion(1);
    await old.close();
    store = await SaveStore.openAt(
      databaseFactoryFfi,
      filename,
      now: () => now,
    );
    expect(await store.read(), {'version': 1, 'score': 7});
    expect(await store.readHistory(), isEmpty);
    await store.addHistory('catalog', {'a': 0});
    expect(await store.readHistory(), {
      'catalog': {'a': 0},
    });
  });

  test('deletes corrupt and incompatible payloads safely', () async {
    final raw = await databaseFactoryFfi.openDatabase(
      filename,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      for (final payload in ['{', '[]', '{}', '{"version":2}']) {
        await raw.insert('save_slot', {
          'id': 1,
          'saved_at': now.millisecondsSinceEpoch,
          'payload': payload,
        });
        expect(await store.read(), isNull);
        expect(await raw.query('save_slot'), isEmpty);
      }
    } finally {
      await raw.close();
    }
  });
}
