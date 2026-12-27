import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';
import '../test/integration/sqlite_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Native private directory and SQLite survive app tree restart', (
    t,
  ) async {
    const channel = MethodChannel('party_battle/save');
    final root = await channel.invokeMethod<String>('directory');
    expect(root, isNotEmpty);
    final dir = await Directory(root!).createTemp('pb-integration-');
    try {
      await sqliteFlow(t, databaseFactory, dir);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
