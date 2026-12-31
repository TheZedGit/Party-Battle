import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/settings.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import '../test/integration/sqlite_flow.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Native judge channel responds without opening the microphone', (
    t,
  ) async {
    const judge = MethodChannel('party_battle/judge');
    expect(await judge.invokeMethod<int>('uptime'), isPositive);
    expect(await judge.invokeMethod<bool>('prepare'), isTrue);
    expect(await judge.invokeMethod<bool>('prepare'), isTrue);
    expect(
      await judge.invokeMethod<bool>('start', {
        'id': 'voice-check-expired',

        'ms': 0,
      }),
      isFalse,
    );

    await t.pumpWidget(const MaterialApp(home: SettingsPage()));
    await t.scrollUntilVisible(
      find.text('Δοκιμή φωνής'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('Δοκιμή φωνής'));
    await t.pumpAndSettle();
    await t.tap(find.text('Δοκιμή φωνής'));
    await t.pumpAndSettle();
    expect(find.text('Έναρξη μικροφώνου'), findsOneWidget);
    expect(find.textContaining('0/200'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    expect(
      await judge.invokeMethod<bool>('stop', {'id': 'voice-check-idle'}),
      isTrue,
    );
  });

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

  testWidgets(
    'Native feedback channel and isolated private settings database',
    (tester) async {
      const feedback = MethodChannel('party_battle/feedback');
      Future<bool?> play(String cue) => feedback.invokeMethod<bool>('play', {
        'cue': cue,
        'sound': true,
        'haptic': false,
      });
      expect(await play('unknown'), isFalse);
      for (final cue in GameCue.values) {
        expect(await play(cue.name), isTrue, reason: cue.name);
      }

      const save = MethodChannel('party_battle/save');
      final root = await save.invokeMethod<String>('directory');
      expect(root, isNotEmpty);
      final dir = await Directory(root!).createTemp('pb-settings-integration-');
      try {
        final filename = path.join(dir.path, 'settings.sqlite');
        var store = await SqliteSettingsStore.openAt(databaseFactory, filename);
        try {
          final controller = await SettingsController.load(() async => store);
          expect(controller.value.theme, ThemeMode.system);
          await controller.setTheme(ThemeMode.dark);
          await controller.setSound(false);
          await controller.setFinalVibration(true);
          expect(controller.storageFailed, isFalse);
          controller.dispose();
        } finally {
          await store.close();
        }
        store = await SqliteSettingsStore.openAt(databaseFactory, filename);
        try {
          final controller = await SettingsController.load(() async => store);
          expect(controller.value.theme, ThemeMode.dark);
          expect(controller.value.sound, isFalse);
          expect(controller.value.haptic, isTrue);
          expect(controller.value.finalVibration, isTrue);
          controller.dispose();
        } finally {
          await store.close();
        }
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
