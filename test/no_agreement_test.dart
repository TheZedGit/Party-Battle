import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/words.dart';

import 'actions_test.dart' as actions;
import 'words_test.dart' as words;

const _split = 'Δεν συμφωνούμε · 0 πόντοι';

void main() {
  final tap = words.tap;

  Future<void> open(WidgetTester t, Widget game) =>
      t.pumpWidget(MaterialApp(home: Scaffold(body: game)));

  List<RowData> cards(String file) =>
      (jsonDecode(File('content/el/$file.json').readAsStringSync())['cards']
              as List)
          .cast<RowData>();

  bool locked(WidgetTester t, String label) =>
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, label))
          .enabled ==
      false;

  testWidgets('Head Guess gives zero for every card in dispute', (t) async {
    await open(t, ActionGame(session: actions.Fixture('Head Guess')));
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (final call in ['Σωστό', 'Σωστό', 'Πάσο']) {
      await tap(t, call);
    }
    await t.pump(const Duration(seconds: 45));
    expect(find.text(_split), findsNothing);
    final rows = find.byType(CheckboxListTile);
    for (final i in [0, 2]) {
      await t.ensureVisible(rows.at(i));
      await t.tap(rows.at(i));
      await t.pump();
    }
    expect(locked(t, 'Κλείδωμα σκορ'), isTrue);
    await tap(t, _split);
    expect(find.textContaining('·  +1'), findsOneWidget);
    await tap(t, 'Κλείδωμα σκορ');
    expect(find.text('Άλφα  1   •   0  Βήτα'), findsOneWidget);
  });

  testWidgets('a new change after no agreement asks the captains again', (
    t,
  ) async {
    await open(t, ActionGame(session: actions.Fixture('Head Guess')));
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await tap(t, 'Σωστό');
    await tap(t, 'Σωστό');
    await t.pump(const Duration(seconds: 45));
    final rows = find.byType(CheckboxListTile);
    await t.tap(rows.at(0));
    await t.pump();
    await tap(t, _split);
    expect(locked(t, 'Κλείδωμα σκορ'), isFalse);
    await t.ensureVisible(rows.at(1));
    await t.tap(rows.at(1));
    await t.pump();
    expect(locked(t, 'Κλείδωμα σκορ'), isTrue);
  });

  testWidgets('Ten Seconds offers no rebound on a card in dispute', (t) async {
    final s = actions.Fixture('Ten Seconds');
    await open(t, ActionGame(session: s));
    Future<void> attempt({required bool correct}) async {
      await tap(t, 'Έτοιμος');
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await tap(t, 'Έναρξη 10″');
      if (correct) {
        await tap(t, 'Τρεις σωστές');
      } else {
        await t.pump(const Duration(seconds: 10));
      }
    }

    await attempt(correct: true);
    await tap(t, 'Κλείδωμα σκορ');
    for (int i = 1; i < 3; i++) {
      await attempt(correct: false);
      await tap(t, 'Κλείδωμα σκορ');
    }
    // Άλφα leads, so a plain miss here would offer Βήτα a rebound.
    await attempt(correct: true);
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pump();
    await tap(t, _split);
    await tap(t, 'Κλείδωμα σκορ');
    expect(find.text('Comeback Rebound'), findsNothing);
    expect(find.text('Άλφα  2   •   0  Βήτα'), findsOneWidget);
  });

  testWidgets('Rapid Quiz gives zero when the decision stays in dispute', (
    t,
  ) async {
    final s = Session(
      game: 'Rapid Quiz',
      profile: 'Standard',
      teams: const ['Άλφα', 'Βήτα'],
      players: const [
        ['Α1', 'Α2'],
        ['Β1', 'Β2'],
      ],
      first: 0,
      cards: cards('quiz').where((c) => c['profile'] == 'Standard').toList(),
      seen: (_) {},
      finish: (_) {},
    );
    await open(t, QuizGame(session: s));
    await tap(t, 'Έτοιμοι');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (final label in [
      'Χρόνος 10″',
      'Απάντησαν',
      'Λάθος',
      'Αλλαγή απόφασης',
      'Σωστό',
    ]) {
      await tap(t, label);
    }
    expect(locked(t, 'Κλείδωμα'), isTrue);
    await tap(t, _split);
    expect(find.text('Χωρίς πόντο'), findsOneWidget);
    expect(locked(t, 'Κλείδωμα'), isFalse);
  });

  testWidgets('Word Rush gives zero for a word in dispute', (t) async {
    final s = words.Fixture('Word Rush', cards('rush'));
    await open(t, WordsGame(session: s));
    await words.readyRush(t, s.teams);
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (int i = 0; i < 10; i++) {
      await tap(t, i == 1 ? 'Λάθος' : 'Σωστό');
    }
    final rows = find.byType(CheckboxListTile);
    for (final i in [0, 1]) {
      await t.ensureVisible(rows.at(i));
      await t.tap(rows.at(i));
      await t.pump();
    }
    await tap(t, _split);
    await tap(t, 'Κλείδωμα σκορ');
    expect(find.text('${s.teams.first}  ·  4  (+0)'), findsOneWidget);
    expect(find.text('${s.teams.last}  ·  4  (+0)'), findsOneWidget);
  });

  testWidgets('Popular Answer gives zero for an answer in dispute', (t) async {
    final s = words.Fixture(
      'Popular Answer',
      List.generate(4, (i) => words.survey()..['id'] = 'test-$i'),
    );
    await open(t, WordsGame(session: s));
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await tap(t, 'Δόθηκε απάντηση');
    await t.enterText(find.byType(TextField), 'Όροος 0');
    await tap(t, 'Έλεγχος');
    await tap(t, 'Κλέψιμο');
    await t.pump(const Duration(seconds: 20));
    await tap(t, 'Χωρίς πόντους');
    await t.pumpAndSettle();
    await tap(t, 'Θέση 1 · Λέξη 0');
    await t.pumpAndSettle();
    await tap(t, _split);
    await tap(t, 'Κλείδωμα σκορ');
    expect(find.text('${s.teams.first}  ·  0  (+0)'), findsOneWidget);
  });

  testWidgets('Wordplay gives zero for every card in dispute', (t) async {
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final game = MatchGame(
      deck,
      deck.categories.take(3).toSet(),
      'Standard',
      first: 0,
    );
    await t.pumpWidget(
      MaterialApp(
        home: TableGame(
          game: game,
          teams: const ['Άλφα', 'Βήτα'],
          players: const [
            ['Α1', 'Α2'],
            ['Β1', 'Β2'],
          ],
          onExit: () {},
        ),
      ),
    );
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (final call in ['Σωστό', 'Σωστό', 'Πάσο']) {
      await tap(t, call);
    }
    await t.pump(const Duration(seconds: 60));
    void change(int i, Outcome to) => t
        .widget<DropdownButton<Outcome>>(
          find.byType(DropdownButton<Outcome>).at(i),
        )
        .onChanged!(to);
    change(0, Outcome.violation);
    await t.pump();
    change(2, Outcome.correct);
    await t.pump();
    expect(locked(t, 'Κλείδωμα σκορ'), isTrue);
    await tap(t, _split);
    await tap(t, 'Κλείδωμα σκορ');
    expect(game.scores, [2, 0]);
  });
}
