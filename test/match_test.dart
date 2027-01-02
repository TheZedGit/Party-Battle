import 'dart:io';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/game.dart';

void main() {
  testWidgets(
    'four turns, privacy, countdown, penalty, review, final and replay',
    (t) async {
      t.view.physicalSize = const Size(375, 667);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final deck = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final game = MatchGame(deck, deck.categories.take(3).toSet(), 'Standard');
      bool done = false;
      const channel = MethodChannel('party_battle/judge');
      final messenger = t.binding.defaultBinaryMessenger;
      final permission = Completer<bool>();
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'permission') return permission.future;
        calls.add(call);
        return true;
      });
      await t.pumpWidget(
        MaterialApp(
          home: TableGame(
            game: game,
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α', 'Β'],
              ['Γ', 'Δ'],
            ],
            onExit: () {
              done = true;
            },
          ),
        ),
      );
      Future<void> tap(String label) async {
        final f = find.text(label);
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pump();
      }

      for (int i = 0; i < 4; i++) {
        expect(game.current, isNull);
        await tap('Έτοιμος');
        await t.tap(find.text('Έναρξη'));
        await t.tap(find.text('Έναρξη'));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        expect(game.current, isNull);
        expect(find.text('Smart Judge'), findsNothing);
        await t.pump(const Duration(seconds: 1));
        expect(find.text(game.current!.target), findsOneWidget);
        expect(find.text('Έναρξη μικροφώνου'), findsOneWidget);
        if (i == 0) {
          expect(calls, isEmpty);
          final card = game.current!;
          await tap('Έναρξη μικροφώνου');
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          await t.pump();
          expect(find.text(card.target), findsNothing);
          permission.complete(true);
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await t.pump();
          expect(calls, isEmpty);
          expect(find.text(card.target), findsNothing);
          await tap('Συνέχεια');
          await t.pump();
          expect(calls.single.method, 'start');
          final done = Completer<void>();
          messenger.handlePlatformMessage(
            channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('text', {
                'id': calls.single.arguments['id'],
                'text': card.forbidden.first,
              }),
            ),
            (_) => done.complete(),
          );
          await done.future;
          await t.pump();
          expect(
            find.text('Εντοπίστηκε: ${card.forbidden.first}'),
            findsOneWidget,
          );
          expect(game.current, same(card));
          expect(game.points, 0);
          expect(game.entries, isEmpty);
        }
        await t.tap(find.text('Σωστό'));
        await t.tap(find.text('Σωστό'));
        await t.pump();
        expect(game.points, 2);
        if (i == 0) {
          // The next card of the same turn listens in a session of its own.
          await t.pump();
          expect(calls.map((c) => c.method), ['start', 'stop', 'start']);
          expect(calls.last.arguments['id'], isNot(calls[0].arguments['id']));
        } else {
          expect(calls.last.method, 'stop', reason: 'closed until pressed');
        }
        for (int j = 0; j < 3; j++) {
          await t.tap(find.text(j < 2 ? 'Πάσο' : 'Πάσο −3″'));
          await t.pump();
        }
        expect(game.remaining, 57);
        await t.pump(const Duration(seconds: 57));
        await t.pumpAndSettle();
        expect(find.text('Ανασκόπηση'), findsOneWidget);
        expect(find.text('Smart Judge'), findsNothing);
        await tap('Κλείδωμα σκορ');
        await t.pumpAndSettle();
      }
      expect(game.scores, [4, 4]);
      expect(find.text('Ισοπαλία!'), findsOneWidget);
      await tap('Νέα παρτίδα');
      expect(done, true);
    },
  );
}
