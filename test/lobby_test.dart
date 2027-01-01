import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/lobby.dart';

void main() {
  testWidgets('A replay warns before using a partially seen deck', (
    tester,
  ) async {
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final previous = MatchGame(deck, {
      'Everyday Life',
      'Food & Drinks',
      'Sports',
    }, 'Standard')..start(1);
    for (var i = 0; i < 36; i++) {
      previous.mark(Outcome.correct);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Lobby(deck: deck, onStart: (_, _, _, _) {}),
      ),
    );
    for (final action in [
      'Νέα παρτίδα',
      'Συνέχεια',
      'Αλλαγή κατηγοριών',
      'Συνέχεια',
      'Αποδοχή',
    ]) {
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('play')), findsOneWidget);
  });

  testWidgets('Setup validates categories and teams, then starts with edits', (
    tester,
  ) async {
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final starts = <List<Object>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Lobby(
          deck: deck,
          onStart: (categories, profile, teams, players) {
            starts.add([categories, profile, teams, players]);
          },
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Πώς παίζεται'));
    await tap(find.text('Κατάλαβα'));
    await tap(find.byKey(const Key('new-game')));
    await tap(find.text('Competitive'));
    await tap(find.text('Αθλητισμός'));
    final next = find.byKey(const Key('continue'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tap(find.text('Τεχνολογία'));
    await tap(next);
    final name = find.byKey(const Key('team-0'));
    final play = find.byKey(const Key('play'));
    await tester.enterText(name, '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(play).onPressed, isNull);
    await tester.enterText(name, 'Λύκοι');
    await tester.pump();
    await tap(find.byKey(const Key('add-0')));
    await tap(play);
    expect(starts.single[0], {'Everyday Life', 'Food & Drinks', 'Technology'});
    expect(starts.single[1], 'Competitive');
    expect((starts.single[2] as List<String>).first, '★ Λύκοι');
    expect((starts.single[3] as List<List<String>>).first, hasLength(3));
  });

  testWidgets('Narrow dark layout is usable with larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
          child: Lobby(
            deck: Deck.fromJson(
              File('content/el/wordplay.json').readAsStringSync(),
            ),
            onStart: (_, _, _, _) {},
          ),
        ),
      ),
    );
    for (final key in ['new-game', 'continue']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.byKey(const Key('play')), findsOneWidget);
  });
}
