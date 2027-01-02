import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

class SaveStore {
  SaveStore._(this._database, this._now);

  static const _platform = MethodChannel('party_battle/save');
  static const _table = 'save_slot';
  static const _version = 1;
  static const _lifetime = Duration(hours: 24);
  static const _history = 'seen_card';

  /// How long a card counts as recently played.
  static const recent = Duration(days: 30);

  final Database _database;
  final DateTime Function() _now;
  Future<void> _tail = Future<void>.value();
  Future<void>? _closing;

  static Future<SaveStore?> open() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
    final directory = await _platform.invokeMethod<String>('directory');
    if (directory == null || directory.isEmpty) {
      throw StateError('Private save directory is unavailable.');
    }
    return openAt(databaseFactory, path.join(directory, 'resume.sqlite'));
  }

  @visibleForTesting
  static Future<SaveStore> openAt(
    DatabaseFactory factory,
    String filename, {
    DateTime Function() now = DateTime.now,
  }) async {
    final database = await factory.openDatabase(
      filename,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, from, to) => _createHistory(db),
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_table (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              saved_at INTEGER NOT NULL,
              payload TEXT NOT NULL
            )
          ''');
          await _createHistory(db);
        },
      ),
    );
    return SaveStore._(database, now);
  }

  static Future<void> _createHistory(Database db) => db.execute('''
    CREATE TABLE $_history (
      deck TEXT NOT NULL,
      card TEXT NOT NULL,
      reveal INTEGER NOT NULL,
      seen_at INTEGER NOT NULL,
      PRIMARY KEY (deck, card)
    )
  ''');

  /// Recently played cards of every deck, each with its place in reveal order.
  Future<Map<String, Map<String, int>>> readHistory() => _enqueue(() async {
    final limit = _now().subtract(recent).millisecondsSinceEpoch;
    await _database.delete(_history, where: 'seen_at <= ?', whereArgs: [limit]);
    final decks = <String, Map<String, int>>{};
    for (final row in await _database.query(_history)) {
      (decks[row['deck'] as String] ??= {})[row['card'] as String] =
          row['reveal'] as int;
    }
    return decks;
  });

  Future<void> addHistory(String deck, Map<String, int> cards) {
    final seenAt = _now().millisecondsSinceEpoch;
    return _enqueue(() async {
      final batch = _database.batch();
      for (final MapEntry(:key, :value) in cards.entries) {
        batch.insert(_history, {
          'deck': deck,
          'card': key,
          'reveal': value,
          'seen_at': seenAt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<Map<String, dynamic>?> read() => _enqueue(
    () => _database.transaction((transaction) async {
      final rows = await transaction.query(_table);
      if (rows.isEmpty) return null;
      final row = rows.single;
      final savedAt = row['saved_at'];
      final now = _now().millisecondsSinceEpoch;
      final payload = row['payload'];
      if (savedAt is int &&
          savedAt <= now &&
          savedAt > now - _lifetime.inMilliseconds &&
          payload is String) {
        try {
          final decoded = jsonDecode(payload);
          if (decoded is Map<String, dynamic> && _isCurrentVersion(decoded)) {
            return decoded;
          }
        } on FormatException {
          // A malformed payload is unusable.
        }
      }
      await transaction.delete(_table);
      return null;
    }),
  );

  Future<void> write(Map<String, dynamic> data) async {
    if (!_isCurrentVersion(data)) {
      throw ArgumentError('Unsupported save version.');
    }
    final payload = jsonEncode(data);
    final savedAt = _now().millisecondsSinceEpoch;
    await _enqueue(() async {
      await _database.insert(_table, {
        'id': 1,
        'saved_at': savedAt,
        'payload': payload,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> clear() => _enqueue(() async {
    await _database.delete(_table);
  });

  Future<void> close() => _closing ??= _tail.then((_) => _database.close());

  Future<T> _enqueue<T>(Future<T> Function() action) {
    if (_closing != null) {
      return Future<T>.error(StateError('Save store is closed.'));
    }
    final operation = _tail.then((_) => action());
    _tail = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return operation;
  }

  static bool _isCurrentVersion(Map<String, dynamic> data) =>
      data['version'] is int && data['version'] == _version;
}
