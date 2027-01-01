import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/tournament.dart';
import 'package:party_battle/words.dart';

import 'actions_test.dart' as actions;
import 'words_test.dart' as words;

void main() {
  testWidgets('Rapid Fire counts three correct answers as one attempt', (
    t,
  ) async {
    final source = jsonDecode(File('content/el/quiz.json').readAsStringSync());
    final tournament = Tournament(
      games: ['Rapid Quiz', 'Head Guess', 'Rank It'],
      profile: 'Standard',
      teams: ['Άλφα', 'Βήτα'],
      players: [
        ['Α1', 'Α2'],
        ['Β1', 'Β2'],
      ],
      first: 0,
    )..begin([true, true]);
    final session = Session(
      game: tournament.game,
      profile: tournament.profile,
      teams: tournament.teams,
      players: tournament.players,
      first: tournament.first,
      cards: (source['cards'] as List)
          .cast<RowData>()
          .where((card) => card['profile'] == tournament.profile)
          .toList(),
      seen: (_) {},
      finish: (_) {},
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TournamentScope(
            tournament: tournament,
            child: QuizGame(session: session),
          ),
        ),
      ),
    );
    for (int question = 0; question < 3; question++) {
      if (question == 0) {
        await words.tap(t, 'Έτοιμοι');
        await words.tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }
      await words.tap(t, 'Χρόνος 10″');
      await words.tap(t, 'Απάντησαν');
      await words.tap(t, 'Σωστό');
      expect(tournament.progress, [0, 0]);
      await words.tap(t, 'Κλείδωμα');
      expect(tournament.progress, [question == 2 ? 1 : 0, 0]);
    }
  });

  testWidgets(
    'Wordplay preserves tournament on cancel and settles corrections',
    (t) async {
      final tournament = Tournament(
        games: ['Head Guess', 'Wordplay', 'Rank It'],
        profile: 'Standard',
        teams: ['Άλφα', 'Βήτα'],
        players: [
          ['Α1', 'Α2'],
          ['Β1', 'Β2'],
        ],
        first: 0,
      )..begin([true, true]);
      for (int team = 0; team < 2; team++) {
        tournament.settle(0, team, 1);
        tournament.settle(1, team, 1);
      }
      tournament
        ..complete([2, 2])
        ..advance()
        ..begin([true, true]);
      final deck = Deck.fromJson(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      final game = MatchGame(
        deck,
        deck.categories.take(3).toSet(),
        tournament.profile,
        first: tournament.first,
      );
      var exited = false;
      await t.pumpWidget(
        MaterialApp(
          home: TournamentScope(
            tournament: tournament,
            child: TableGame(
              game: game,
              teams: tournament.teams,
              players: tournament.players,
              onExit: () => exited = true,
            ),
          ),
        ),
      );
      await words.tap(t, 'Έξοδος από την παρτίδα');
      await t.pumpAndSettle();
      expect(find.text('Τέλος τουρνουά;'), findsOneWidget);
      expect(
        find.textContaining('τερματίζει ολόκληρο το τουρνουά'),
        findsOneWidget,
      );
      await words.tap(t, 'Άκυρο');
      await t.pumpAndSettle();
      expect(exited, isFalse);
      for (int turn = 0; turn < 2; turn++) {
        final team = game.team;
        await words.tap(t, 'Έτοιμος');
        // Commit directly to isolate the game integration from the card dialogs.
        tournament.commit(turn, team, true);
        await words.tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        await words.tap(t, turn == 0 ? 'Σωστό' : 'Πάσο');
        await t.pump(const Duration(seconds: 60));
        final decision = find.byType(DropdownButton<Outcome>).first;
        t.widget<DropdownButton<Outcome>>(decision).onChanged!(
          turn == 0 ? Outcome.pass : Outcome.correct,
        );
        await t.pump();
        for (final name in tournament.teams) {
          final approval = find.widgetWithText(CheckboxListTile, name);
          await t.ensureVisible(approval);
          await t.tap(approval);
          await t.pump();
        }
        final lock = find.widgetWithText(FilledButton, 'Κλείδωμα σκορ');
        await t.ensureVisible(lock);
        final confirm = t.widget<FilledButton>(lock).onPressed!;
        confirm();
        confirm();
        await t.pump();
        expect(game.scores, turn == 0 ? [0, 0] : [3, 0]);
        expect(tournament.progress, turn == 0 ? [0, 0] : [1, 0]);
        expect(tournament.cards[team], false);
      }
    },
  );

  testWidgets('A successful rebound does not count for the Contract', (
    t,
  ) async {
    final session = actions.Fixture('Ten Seconds');
    final tournament = Tournament(
      games: [session.game, 'Head Guess', 'Rank It'],
      profile: session.profile,
      teams: session.teams,
      players: session.players,
      first: session.first,
    )..begin([true, true]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TournamentScope(
            tournament: tournament,
            child: ActionGame(session: session),
          ),
        ),
      ),
    );
    for (int turn = 0; turn < 4; turn++) {
      await words.tap(t, 'Έτοιμος');
      await words.tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await words.tap(t, 'Έναρξη 10″');
      await words.tap(t, turn == 0 ? 'Τρεις σωστές' : 'Πάσο');
      expect(tournament.progress, turn == 0 ? [0, 0] : [1, 0]);
      await words.tap(t, 'Κλείδωμα σκορ');
    }
    await words.tap(t, 'Έναρξη 30″');
    await words.tap(t, 'Σωστό');
    await words.tap(t, 'Κλείδωμα σκορ');
    expect(tournament.progress, [1, 0]);
  });

  testWidgets('A successful steal does not count for the Contract', (t) async {
    final session = words.Fixture(
      'Popular Answer',
      List.generate(4, (i) => words.survey()..['id'] = 'test-$i'),
    );
    final tournament = Tournament(
      games: [session.game, 'Head Guess', 'Rank It'],
      profile: session.profile,
      teams: session.teams,
      players: session.players,
      first: session.first,
    )..begin([true, true]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TournamentScope(
            tournament: tournament,
            child: WordsGame(session: session),
          ),
        ),
      ),
    );
    Future<void> answer(String value) async {
      await words.tap(t, 'Δόθηκε απάντηση');
      await t.enterText(find.byType(TextField), value);
      await words.tap(t, 'Έλεγχος');
    }

    await words.tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await answer('Λέξη 0');
    await answer('Λέξη 0');
    await words.tap(t, 'Κλέψιμο');
    await answer('Λέξη 1');
    expect(tournament.progress, [0, 0]);
    await words.tap(t, 'Κλείδωμα σκορ');
    expect(tournament.progress, [1, 0]);
  });
}
