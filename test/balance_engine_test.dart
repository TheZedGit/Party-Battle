import 'package:flutter_test/flutter_test.dart';

import '../tool/balance_engine.dart';

const profiles = ['Casual', 'Standard', 'Competitive'];
const schedules = [
  ['Rapid Quiz', 'Rank It', 'Ten Seconds', 'Popular Answer'],
  ['Charades', 'Wordplay', 'Head Guess', 'Word Rush'],
];
const strategies = [Strategy.early, Strategy.late];

Object data(GameResult result, {bool mirror = false}) {
  Iterable<T> teams<T>(List<T> values) => mirror ? values.reversed : values;
  return [
    result.game,
    mirror ? 1 - result.first : result.first,
    teams(result.scores),
    teams(result.standings),
    teams(result.bonuses),
    teams(result.rewards),
    teams(result.spent),
    teams(result.successes),
    teams(result.extras),
  ];
}

List<GameResult> run(
  List<String> games, {
  int seed = 0,
  int first = 0,
  String profile = 'Standard',
  List<Strategy> choices = strategies,
  bool mirror = false,
}) => simulate(
  games: games,
  profile: profile,
  first: first,
  seed: seed,
  strategies: choices,
  mirror: mirror,
);

void main() {
  test(
    'seeded games are reproducible and swapping teams mirrors every result',
    () {
      for (final games in schedules) {
        for (final profile in profiles) {
          for (var seed = 0; seed < 30; seed++) {
            final normal = run(games, profile: profile, seed: seed);
            final repeated = run(games, profile: profile, seed: seed);
            final mirrored = run(
              games,
              profile: profile,
              seed: seed,
              first: 1,
              choices: strategies.reversed.toList(),
              mirror: true,
            );
            expect(repeated.map(data), normal.map(data));
            expect(
              mirrored.map((r) => data(r, mirror: true)),
              normal.map(data),
            );
          }
        }
      }
    },
  );

  test('tournament settles wins, draws, contract rewards and spent cards', () {
    final sawExtras = <String>{};
    var sawDraw = false;
    var sawMissedCard = false;
    for (final games in schedules) {
      for (final profile in profiles) {
        for (var seed = 0; seed < 90; seed++) {
          final results = run(games, profile: profile, seed: seed);
          final off = run(
            games,
            profile: profile,
            seed: seed,
            choices: const [Strategy.off, Strategy.off],
          );
          final standings = [0, 0];
          var cards = [false, false];
          for (var i = 0; i < results.length; i++) {
            final r = results[i];
            expect(r.first, i % 2);
            expect(r.successes, off[i].successes);
            expect(off[i].spent, [false, false]);
            expect(off[i].rewards, [false, false]);
            expect(off[i].bonuses, [0, 0]);
            if (r.extras.any((points) => points > 0)) sawExtras.add(r.game);
            for (var team = 0; team < 2; team++) {
              final diff = r.scores[team] - r.scores[1 - team];
              if (diff == 0) sawDraw = true;
              standings[team] += diff > 0 ? 3 : (diff == 0 ? 1 : 0);
              expect(
                r.rewards[team],
                i < results.length - 1 && r.successes[team] >= 2,
              );
              expect(r.spent[team], cards[team]);
              expect(
                r.bonuses[team],
                inInclusiveRange(0, r.spent[team] ? 1 : 0),
              );
              expect(
                r.scores[team] - r.bonuses[team] - r.extras[team],
                off[i].scores[team] - off[i].extras[team],
              );
              if (r.spent[team] && r.bonuses[team] == 0) sawMissedCard = true;
            }
            expect(r.standings, standings);
            cards = r.rewards;
          }
        }
      }
    }
    expect(sawExtras, {'Ten Seconds', 'Popular Answer'});
    expect(sawDraw, isTrue);
    expect(sawMissedCard, isTrue);
  });

  test('swapping the starter preserves each team’s solo attempt draws', () {
    const off = [Strategy.off, Strategy.off];
    for (final games in schedules) {
      for (final profile in profiles) {
        for (var seed = 0; seed < 40; seed++) {
          final normal = run(games, seed: seed, profile: profile, choices: off);
          final swapped = run(
            games,
            seed: seed,
            profile: profile,
            choices: off,
            first: 1,
          );
          for (var i = 0; i < games.length; i++) {
            // Alternation can change how quickly accepted words become scarce.
            if (games[i] == 'Word Rush') continue;
            expect(swapped[i].successes, normal[i].successes, reason: games[i]);
            for (var team = 0; team < 2; team++) {
              expect(
                swapped[i].scores[team] - swapped[i].extras[team],
                normal[i].scores[team] - normal[i].extras[team],
                reason: games[i],
              );
            }
          }
        }
      }
    }
  });

  test('scheduled scoring and extra points stay within game limits', () {
    const limits = {
      'Rapid Quiz': (18, 5, 0),
      'Rank It': (10, 4, 0),
      'Ten Seconds': (8, 4, 4),
      'Popular Answer': (30, 2, 10),
      'Charades': (6, 3, 0),
      'Wordplay': (60, 2, 0),
      'Head Guess': (30, 2, 0),
      'Word Rush': (20, 4, 0),
    };
    for (final games in schedules) {
      for (var seed = 0; seed < 40; seed++) {
        for (final r in run(games, seed: seed, profile: 'Casual')) {
          final (base, successes, extras) = limits[r.game]!;
          for (var team = 0; team < 2; team++) {
            final points = r.scores[team] - r.bonuses[team] - r.extras[team];
            expect(points, inInclusiveRange(0, base), reason: r.game);
            expect(
              r.successes[team],
              inInclusiveRange(0, successes),
              reason: r.game,
            );
            expect(r.extras[team], inInclusiveRange(0, extras), reason: r.game);
          }
          if (r.game == 'Popular Answer') {
            final total =
                r.scores[0] + r.scores[1] - r.bonuses[0] - r.bonuses[1];
            expect(total, lessThanOrEqualTo(4 * 15));
          }
        }
      }
    }
  });

  test('early and late consume cards on different scheduled attempts', () {
    const games = ['Head Guess', 'Rank It', 'Charades'];
    var earlyBonus = 0;
    var lateBonus = 0;
    for (var seed = 0; seed < 60; seed++) {
      final early = run(
        games,
        seed: seed,
        choices: const [Strategy.early, Strategy.early],
      )[1];
      final late = run(
        games,
        seed: seed,
        choices: const [Strategy.late, Strategy.late],
      )[1];
      expect(early.spent, late.spent);
      earlyBonus += early.bonuses[0] + early.bonuses[1];
      lateBonus += late.bonuses[0] + late.bonuses[1];
    }
    expect(earlyBonus, greaterThan(lateBonus));
  });

  test(
    'profile changes synthetic outcomes and keyed draws survive game reordering',
    () {
      const off = [Strategy.off, Strategy.off];
      final games = schedules.first;
      var casualTotal = 0;
      var competitiveTotal = 0;
      for (var seed = 0; seed < 40; seed++) {
        final casual = run(games, seed: seed, choices: off, profile: 'Casual');
        final competitive = run(
          games,
          seed: seed,
          choices: off,
          profile: 'Competitive',
        );
        final reordered = run(
          [games[2], games[1], games[0], games[3]],
          seed: seed,
          choices: off,
          profile: 'Casual',
        );
        for (final r in casual) {
          final sameGame = reordered.singleWhere(
            (other) => other.game == r.game,
          );
          expect(r.scores, sameGame.scores);
          expect(r.successes, sameGame.successes);
          casualTotal += r.scores.reduce((a, b) => a + b);
        }
        for (final r in competitive) {
          competitiveTotal += r.scores.reduce((a, b) => a + b);
        }
      }
      expect(casualTotal, greaterThan(competitiveTotal));
    },
  );
}
