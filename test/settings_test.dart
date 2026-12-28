import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/save_store.dart';
import 'package:party_battle/settings.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'SQLite retains queued preferences independently of the match',
    () async {
      final directory = await Directory.systemTemp.createTemp('pb_settings_');
      addTearDown(() => directory.delete(recursive: true));
      final filename = path.join(directory.path, 'settings.sqlite');
      final match = await SaveStore.openAt(
        databaseFactoryFfiNoIsolate,
        path.join(directory.path, 'resume.sqlite'),
      );
      addTearDown(match.close);
      await match.write({'version': 1, 'score': 5});
      final store = await SqliteSettingsStore.openAt(
        databaseFactoryFfiNoIsolate,
        filename,
      );
      final settings = await SettingsController.load(() async => store);
      expect(settings.value.theme, ThemeMode.system);
      expect(settings.value.sound, isTrue);
      expect(settings.value.haptic, isTrue);
      expect(settings.value.finalVibration, isFalse);
      await Future.wait([
        settings.setTheme(ThemeMode.light),
        settings.setSound(false),
        settings.setFinalVibration(true),
        settings.setTheme(ThemeMode.dark),
      ]);
      expect(await match.read(), {'version': 1, 'score': 5});
      await match.clear();
      await store.close();
      final reopened = await SqliteSettingsStore.openAt(
        databaseFactoryFfiNoIsolate,
        filename,
      );
      addTearDown(reopened.close);
      final restored = await SettingsController.load(() async => reopened);
      expect(restored.value.theme, ThemeMode.dark);
      expect(restored.value.sound, isFalse);
      expect(restored.value.haptic, isTrue);
      expect(restored.value.finalVibration, isTrue);
    },
  );

  test(
    'store errors keep preferences usable and report failed storage',
    () async {
      final settings = await SettingsController.load(() async {
        throw StateError('storage unavailable');
      });
      expect(settings.storageFailed, isTrue);
      await settings.setTheme(ThemeMode.dark);
      expect(settings.value.theme, ThemeMode.dark);
    },
  );

  testWidgets(
    'app tree restart displays persisted settings and reports failures',
    (tester) async {
      final deck = Deck.fromJson(
        (await tester.runAsync(
          () => rootBundle.loadString('content/el/wordplay.json'),
        ))!,
      );
      final catalog = (await tester.runAsync(Catalog.load))!;
      final restored = await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'pb_settings_app_',
        );
        try {
          final filename = path.join(directory.path, 'settings.sqlite');
          var store = await SqliteSettingsStore.openAt(
            databaseFactoryFfiNoIsolate,
            filename,
          );
          try {
            final initial = await SettingsController.load(() async => store);
            await initial.setTheme(ThemeMode.dark);
            await initial.setHaptic(false);
            initial.dispose();
          } finally {
            await store.close();
          }
          store = await SqliteSettingsStore.openAt(
            databaseFactoryFfiNoIsolate,
            filename,
          );
          try {
            final controller = await SettingsController.load(() async => store);
            expect(controller.storageFailed, isFalse);
            return controller;
          } finally {
            await store.close();
          }
        } finally {
          await directory.delete(recursive: true);
        }
      });
      // Keep the first installation visible before building the restarted app.
      await tester.pumpWidget(PartyBattle(deck: deck, catalog: catalog));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        PartyBattle(deck: deck, catalog: catalog, settings: restored),
      );
      await tester.tap(find.byTooltip('Ρυθμίσεις'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).brightness,
        Brightness.dark,
      );
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('settings-haptic')))
            .value,
        isFalse,
      );
      final failed = await SettingsController.load(() async {
        throw StateError('storage unavailable');
      });
      await tester.pumpWidget(
        PartyBattle(deck: deck, catalog: catalog, settings: failed),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Η αποθήκευση ρυθμίσεων δεν είναι διαθέσιμη'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'gallery opens settings and applies independent feedback and theme',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('party_battle/feedback');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final settings = SettingsController();
      final deck = Deck.fromJson(
        (await tester.runAsync(
          () => rootBundle.loadString('content/el/wordplay.json'),
        ))!,
      );
      final catalog = (await tester.runAsync(Catalog.load))!;
      await tester.pumpWidget(
        PartyBattle(deck: deck, catalog: catalog, settings: settings),
      );
      await tester.tap(find.byTooltip('Ρυθμίσεις'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Σκούρο'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).brightness,
        Brightness.dark,
      );
      final sound = find.byKey(const Key('settings-sound'));
      await tester.tap(sound);
      await tester.pumpAndSettle();
      final preview = find.byTooltip('Δοκιμή · Σωστή απάντηση');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(calls.single.arguments, {
        'cue': 'correct',
        'sound': false,
        'haptic': true,
      });
      final haptic = find.byKey(const Key('settings-haptic'));
      await tester.ensureVisible(haptic);
      await tester.tap(haptic);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('settings-warning')))
            .onChanged,
        isNull,
      );
      await tester.ensureVisible(preview);
      final button = find.ancestor(
        of: preview,
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(button).onPressed, isNull);
    },
  );
}
