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
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_table (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              saved_at INTEGER NOT NULL,
              payload TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    return SaveStore._(database, now);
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
