import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart' show SessionTable;
import 'package:party_battle/main.dart' show TableGame;
import 'package:party_battle/session.dart';

const _teams = ['Άλφα', 'Βήτα'];
const _players = [
  ['Α1', 'Α2'],
  ['Β1', 'Β2'],
];

Widget _session(String game, String file) => SessionTable(
  session: Session(
    game: game,
    profile: 'Standard',
    teams: _teams,
    players: _players,
    cards:
        (jsonDecode(File('content/el/$file.json').readAsStringSync())['cards']
                as List)
            .cast<Map<String, dynamic>>()
            .where(
              (c) =>
                  (c['game'] ?? game) == game &&
                  (c['profile'] ?? 'Standard') == 'Standard',
            )
            .toList(),
    first: 0,
    seen: (_) {},
    finish: (_) {},
  ),
);

Widget _wordplay() {
  final deck = Deck.fromJson(
    File('content/el/wordplay.json').readAsStringSync(),
  );
  return TableGame(
    game: MatchGame(deck, deck.categories.take(3).toSet(), 'Standard'),
    teams: _teams,
    players: _players,
    onExit: () {},
  );
}

void main() {
  Future<void> open(
    WidgetTester t,
    Widget table, {
    bool reader = true,
    double scale = 1,
  }) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            accessibleNavigation: reader,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: table,
      ),
    );
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
    await t.pump();
  }

  Future<void> background(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
  }

  final headphones = find.textContaining('βάλε ακουστικά');
  final forehead = find.textContaining('θα ακούσει τη λέξη');

  for (final (name, table, warning) in [
    ('Wordplay', _wordplay, headphones),
    ('Charades', () => _session('Charades', 'actions'), headphones),
    ('Head Guess', () => _session('Head Guess', 'head'), forehead),
  ]) {
    testWidgets('$name warns screen reader users before the secret card', (
      t,
    ) async {
      final semantics = t.ensureSemantics();
      await open(t, table());
      await tap(t, 'Έτοιμος');
      expect(warning, findsOneWidget);
      expect(
        t.getSemantics(warning),
        isSemantics(isLiveRegion: true),
        reason: 'the reader announces it without a search',
      );
      expect(
        t.getTopLeft(warning).dy,
        lessThan(t.getTopLeft(find.text('Έναρξη')).dy),
      );
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(warning, findsNothing);
      await background(t);
      expect(find.text('Σε παύση'), findsOneWidget);
      expect(warning, findsOneWidget, reason: 'resuming shows the card again');
      semantics.dispose();
    });

    testWidgets('$name shows no warning without a screen reader', (t) async {
      await open(t, table(), reader: false);
      await tap(t, 'Έτοιμος');
      expect(warning, findsNothing);
      await background(t);
      expect(warning, findsNothing);
    });

    testWidgets('$name keeps the warning usable with large text', (t) async {
      await open(t, table(), scale: 2);
      await tap(t, 'Έτοιμος');
      await t.ensureVisible(warning);
      await t.ensureVisible(find.text('Έναρξη'));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a game without secret cards shows no warning', (t) async {
    await open(t, _session('Ten Seconds', 'actions'));
    await tap(t, 'Έτοιμος');
    await background(t);
    expect(headphones, findsNothing);
    expect(forehead, findsNothing);
  });
}
