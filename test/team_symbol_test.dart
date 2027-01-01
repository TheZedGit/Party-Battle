import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart' show SessionTable;
import 'package:party_battle/lobby.dart';
import 'package:party_battle/tournament_flow.dart';

Finder _key(String key) => find.byKey(Key(key));

void main() {
  final deck = Deck.fromJson(
    File('content/el/wordplay.json').readAsStringSync(),
  );

  Future<void> tap(WidgetTester t, String key) async {
    await t.ensureVisible(_key(key));
    await t.tap(_key(key));
    await t.pumpAndSettle();
  }

  ChoiceChip chip(WidgetTester t, String key) =>
      t.widget<ChoiceChip>(_key(key));

  Future<List<List<String>>> lobby(WidgetTester t, {double scale = 1}) async {
    final started = <List<String>>[];
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Lobby(
          deck: deck,
          onStart: (_, _, teams, _) => started.add(teams),
        ),
      ),
    );
    await tap(t, 'new-game');
    await tap(t, 'continue');
    return started;
  }

  testWidgets('teams start with different symbols next to their names', (
    t,
  ) async {
    final started = await lobby(t);
    await tap(t, 'play');
    expect(started, [
      ['★ Αστέρια', '◆ Κεραυνοί'],
    ]);
  });

  testWidgets('a chosen symbol goes with the trimmed name', (t) async {
    final started = await lobby(t);
    await tap(t, 'team-0-symbol-▲');
    await t.enterText(_key('team-0'), '  Γάτες ');
    await t.pumpAndSettle();
    await tap(t, 'play');
    expect(started, [
      ['▲ Γάτες', '◆ Κεραυνοί'],
    ]);
  });

  testWidgets('a symbol belongs to one team until it is released', (t) async {
    await lobby(t);
    expect(chip(t, 'team-0-symbol-★').selected, isTrue);
    expect(chip(t, 'team-1-symbol-★').onSelected, isNull);
    await tap(t, 'team-0-symbol-▲');
    expect(chip(t, 'team-1-symbol-★').onSelected, isNotNull);
    expect(chip(t, 'team-1-symbol-▲').onSelected, isNull);
    await tap(t, 'team-0-symbol-▲');
    expect(chip(t, 'team-0-symbol-▲').selected, isTrue);
  });

  testWidgets('a different symbol does not excuse an equal name', (t) async {
    await lobby(t);
    await t.enterText(_key('team-1'), 'αστέρια');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(_key('play')).onPressed, isNull);
  });

  testWidgets('a screen reader hears the shape and the team', (t) async {
    final semantics = t.ensureSemantics();
    await lobby(t);
    await t.ensureVisible(_key('team-1-symbol-✚'));
    expect(find.bySemanticsLabel('Σύμβολο ομάδας Β: Σταυρός'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('symbols fit a narrow phone with large text', (t) async {
    await lobby(t, scale: 2);
    await tap(t, 'team-1-symbol-✚');
    expect(chip(t, 'team-1-symbol-✚').selected, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('all six symbols share one row on a narrow phone', (t) async {
    await lobby(t);
    final boxes = [
      for (final symbol in ['★', '◆', '●', '▲', '■', '✚'])
        t.getRect(_key('team-0-symbol-$symbol')),
    ];
    expect({for (final box in boxes) box.top}, hasLength(1));
    for (final box in boxes) {
      expect(box.width, greaterThanOrEqualTo(48));
      expect(box.height, greaterThanOrEqualTo(48));
    }
    expect(
      t.getTopLeft(_key('player-0-0')).dy - boxes.first.bottom,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('a tournament keeps the symbols in every game', (t) async {
    final catalog = await t.runAsync(Catalog.load);
    await t.pumpWidget(
      MaterialApp(
        home: TournamentFlow(deck: deck, catalog: catalog!),
      ),
    );
    for (final game in ['Ten Seconds', 'Head Guess', 'Rapid Quiz']) {
      await tap(t, 'tournament-select-$game');
    }
    await tap(t, 'tournament-next');
    await tap(t, 'tournament-next');
    await tap(t, 'tournament-team-1-symbol-●');
    await tap(t, 'tournament-next');
    await tap(t, 'tournament-next');
    expect(t.widget<SessionTable>(find.byType(SessionTable)).session.teams, [
      '★ Αστέρια',
      '● Κεραυνοί',
    ]);
  });
}
