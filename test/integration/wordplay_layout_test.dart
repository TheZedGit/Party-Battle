import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/words.dart';
import '../actions_test.dart' as action;
import '../words_test.dart' as words;
import 'package:party_battle/round_ui.dart';

void main() {
  for (final acting in [true, false]) {
    testWidgets(
      'Long prompts leave the clock and decision available (acting=$acting)',
      (t) async {
        await t.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final session = action.Fixture('Charades');
        for (final c in session.cards) {
          c['action'] = 'Μιμήσου μια επίσκεψη στην παραλία με αέρα. ' * 4;
        }
        await t.pumpWidget(
          MaterialApp(
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: acting
                  ? ActionGame(session: session)
                  : WordsGame(
                      session: words.Fixture(
                        'Popular Answer',
                        List.generate(4, (i) => words.survey()..['id'] = 's$i'),
                      ),
                    ),
            ),
          ),
        );
        for (final l in [if (acting) 'Έτοιμος', 'Έναρξη']) {
          await t.ensureVisible(find.text(l));
          await t.pump();
          await t.tap(find.text(l));
          await t.pump();
        }
        await t.pump(const Duration(seconds: 3));
        final button = find.text(acting ? 'Παράβαση' : 'Δόθηκε απάντηση');
        expect(button.hitTestable(), findsOneWidget);
        expect(find.byType(RoundTimer).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Timed Wordplay keeps timer and actions visible at double text size',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final d = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final g = MatchGame(d, d.categories.take(3).toSet(), 'Standard');
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: TableGame(
            game: g,
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α1', 'Α2'],
              ['Β1', 'Β2'],
            ],
            onExit: () {},
          ),
        ),
      );
      for (final label in ['Έτοιμος', 'Έναρξη']) {
        await t.ensureVisible(find.text(label));
        await t.pump();
        await t.tap(find.text(label));
        await t.pump();
      }
      await t.pump(const Duration(seconds: 3));
      expect(t.takeException(), isNull);
      expect(find.byType(RoundTimer), findsOneWidget);
      const channel = MethodChannel('party_battle/judge');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => true,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await t.tap(find.byTooltip('Έναρξη μικροφώνου'));
      await t.pump();
      expect(
        find.byTooltip('Διακοπή μικροφώνου').hitTestable(),
        findsOneWidget,
      );
      for (final label in ['Σωστό', 'Πάσο', 'Παράβαση']) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      final before = t.getTopLeft(find.text('Σωστό'));
      await t.ensureVisible(find.text(g.current!.forbidden.last));
      await t.pump();
      expect(t.getTopLeft(find.text('Σωστό')), before);
      expect(
        find.byTooltip('Διακοπή μικροφώνου').hitTestable(),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Διακοπή μικροφώνου'));
      await t.pump();
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Hard Wordplay shows all seven restrictions at 360 by 640', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final d = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final g = MatchGame(d, d.categories.take(3).toSet(), 'Standard');
    await t.pumpWidget(
      MaterialApp(
        home: TableGame(
          game: g,
          teams: const ['Άλφα', 'Βήτα'],
          players: const [
            ['Α1', 'Α2'],
            ['Β1', 'Β2'],
          ],
          onExit: () {},
        ),
      ),
    );
    await words.tap(t, 'Έτοιμος');
    final hard = find.textContaining('Hard');
    await t.ensureVisible(hard);
    await t.tap(hard);
    await t.pump();
    await words.tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    final card = g.current!;
    expect(card.forbidden, hasLength(7));
    for (final word in card.forbidden) {
      expect(find.text(word).hitTestable(), findsOneWidget, reason: word);
    }
    expect(find.text('Σωστό').hitTestable(), findsOneWidget);
  });
}
