import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/judge_rules.dart';
import 'package:party_battle/settings.dart';
import 'package:party_battle/voice/session.dart';

void main() {
  test('Ten speakers repeat balanced prompts in both rooms', () {
    final cards =
        jsonDecode(File('content/el/wordplay.json').readAsStringSync())['cards']
            as List;
    final terms = {
      for (final c in cards) ...[
        c['target'],
        for (final profile in c['profiles'].values) ...profile,
      ],
    };
    final texts = <String>{};
    for (var i = 0; i < 200; i++) {
      final p = promptAt(i);
      expect(terms, contains(p.term), reason: p.term);
      expect(
        matchingWordplayTerms(p.text, [p.term]).isNotEmpty,
        p.forbidden,
        reason: p.text,
      );
      expect(p.speaker, i ~/ 20 + 1);
      if (i % 20 < 10) {
        expect(texts.add(p.text), isTrue, reason: p.text);
        final other = promptAt(i + 10);
        expect(other.text, p.text);
        expect(other.noisy, !p.noisy);
      }
      if (i % 10 == 0)
        expect(
          List.generate(10, (j) => promptAt(i + j)).where((p) => p.forbidden),
          hasLength(5),
        );
    }
  });
  testWidgets(
    'Real channel protocol scores prompts and ignores an interrupted attempt',
    (t) async {
      const channel = MethodChannel('party_battle/judge');
      final messenger = t.binding.defaultBinaryMessenger;
      String? id;
      bool ready = false;
      var slow = false;
      messenger.setMockMethodCallHandler(channel, (c) async {
        if (slow && c.method == 'permission')
          await Future<void>.delayed(const Duration(seconds: 14));
        if (c.method == 'start') {
          id = c.arguments['id'];
          return ready;
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> event(String name, [String? text]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(name, {
              'id': id,
              if (name == 'signal') 'level': int.parse(text!),
              if (text != null) ...{'text': text, 'segment': true},
            }),
          ),
          (_) {},
        );
        await t.pump();
      }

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
      expect(id, isNull);
      Future<void> tap(String label) async {
        await t.ensureVisible(find.text(label));
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      await tap('Έναρξη μικροφώνου');
      expect(
        find.textContaining('Whisper εκτός σύνδεσης δεν είναι διαθέσιμη'),
        findsOneWidget,
      );
      ready = true;
      slow = true;
      await tap('Έναρξη μικροφώνου');
      await t.pump(const Duration(seconds: 14));
      await t.pumpAndSettle();
      slow = false;
      expect(find.textContaining('Δεν έχουν φτάσει δείγματα'), findsOneWidget);
      await event('signal', '1');
      expect(find.textContaining('πολύ χαμηλό'), findsOneWidget);
      await event('signal', '2');
      await event('signal', '1');
      expect(find.textContaining('Έφτασε ήχος'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      await event('ended');
      expect(find.textContaining('0/200'), findsOneWidget);
      await tap('Έναρξη μικροφώνου');
      await event('text', promptAt(0).text);
      await event('ended');
      expect(find.textContaining('0/200'), findsOneWidget);
      await tap('Έναρξη μικροφώνου');
      await tap('Διακοπή');
      expect(find.textContaining('0/200'), findsOneWidget);
      for (int i = 0; i < 200; i++) {
        await tap('Έναρξη μικροφώνου');
        await tap('Τέλος φράσης');
        await t.pump(const Duration(milliseconds: 500));
        if (i == 0) {
          await t.pump(const Duration(seconds: 5));
          expect(find.text('Wordplay · 0/200'), findsOneWidget);
          await t.pump(const Duration(milliseconds: 500));
          expect(find.text('Wordplay · 1/200'), findsOneWidget);
        } else {
          if (i == 4) {
            await t.pump(const Duration(milliseconds: 3500));
            expect(find.text('Wordplay · 4/200'), findsOneWidget);
          }
          await event('text', switch (i) {
            10 => 'άλλη λέξη',
            22 => 'ένα βουνό',
            _ => promptAt(i).text,
          });
          await event('ended');
        }
      }
      expect(find.textContaining('Εντός στόχων'), findsOneWidget);
      expect(find.textContaining('200/200'), findsOneWidget);
      expect(find.textContaining('49/50'), findsNWidgets(2));
      expect(
        find.textContaining(
          RegExp(
            r'Ησυχία ·.*\nΕντοπισμοί 49/50 · Ψευδείς συναγερμοί 0/50[\s\S]*Χωρίς κείμενο 1 · Λείπει η ζητούμενη λέξη 0 · Αστοχία κριτή 0',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          RegExp(
            r'Παρέα ·.*\nΕντοπισμοί 49/50 · Ψευδείς συναγερμοί 1/50[\s\S]*Χωρίς κείμενο 0 · Λείπει η ζητούμενη λέξη 1 · Αστοχία κριτή 0',
          ),
        ),
        findsOneWidget,
      );
    },
  );
}
