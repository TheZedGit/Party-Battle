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
      messenger.setMockMethodCallHandler(channel, (c) async {
        if (c.method == 'start') {
          id = c.arguments['id'];
          return ready;
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> event(String name, String text) async {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(name, {'id': id, 'text': text}),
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
      expect(find.textContaining('μη διαθέσιμη'), findsOneWidget);
      ready = true;
      await tap('Έναρξη μικροφώνου');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      await event('ended', '');
      expect(find.textContaining('0/200'), findsOneWidget);
      await tap('Έναρξη μικροφώνου');
      await event('text', promptAt(0).text);
      await event('ended', '');
      expect(find.textContaining('0/200'), findsOneWidget);
      await tap('Έναρξη μικροφώνου');
      await tap('Διακοπή');
      expect(find.textContaining('0/200'), findsOneWidget);
      for (int i = 0; i < 200; i++) {
        await tap('Έναρξη μικροφώνου');
        await tap('Τέλος φράσης');
        await t.pump(const Duration(milliseconds: 500));
        await event('text', promptAt(i).text);
        await t.pump(const Duration(milliseconds: 1600));
        await event('text', promptAt(i).text);
        await event('ended', '');
      }
      expect(find.textContaining('Εντός στόχων'), findsNWidgets(2));
      expect(find.textContaining('200/200'), findsOneWidget);
      expect(find.textContaining('50/50'), findsNWidgets(2));
    },
  );
}
