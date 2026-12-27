import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'sqlite_flow.dart';

void main() {
  testWidgets('Real SQLite reopens on disk with only locked Charades points', (
    t,
  ) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('pb-sqlite-');
    try {
      await sqliteFlow(t, databaseFactoryFfiNoIsolate, dir);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
