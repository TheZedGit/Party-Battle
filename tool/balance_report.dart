import 'dart:math';
import 'package:party_battle/catalog.dart';
import 'balance_engine.dart';

const titles = [
  'Rapid Quiz',
  'Wordplay',
  'Head Guess',
  'Ten Seconds',
  'Charades',
  'Word Rush',
  'Popular Answer',
  'Rank It',
];

/// Each unordered selection once. The seed determines its playing order.
Iterable<List<String>> selections(List<String> options) sync* {
  for (var mask = 0; mask < (1 << options.length); mask++) {
    final pick = [
      for (var i = 0; i < options.length; i++)
        if ((mask & (1 << i)) != 0) options[i],
    ];
    if (pick.length >= 3 && pick.length <= 5) yield pick;
  }
}

class GameStats {
  int played = 0,
      offers = 0,
      rewards = 0,
      spent = 0,
      bonuses = 0,
      changed = 0,
      extras = 0;
  int starterWins = 0, otherWins = 0;
}

class ProfileStats {
  final byGame = {for (final title in titles) title: GameStats()};
  int trials = 0, starterWins = 0, otherWins = 0, draws = 0;
  int runs = 0, earlyHeadToHead = 0, lateHeadToHead = 0, strategyTies = 0;
  int offWins = 0, earlyWins = 0, lateWins = 0, earlyChanges = 0;
}

int _winner(List<int> scores) => scores[0].compareTo(scores[1]);

Map<String, ProfileStats> runBalance({
  required int seed,
  required int repeats,
}) {
  if (repeats < 1) throw ArgumentError.value(repeats, 'repeats');
  final reports = {
    for (final profile in catalogProfiles) profile: ProfileStats(),
  };
  final random = Random(seed);
  for (final pick in selections(titles)) {
    for (var run = 0; run < repeats; run++) {
      final games = List.of(pick)..shuffle(random);
      final trialSeed = random.nextInt(1 << 30);
      for (final entry in reports.entries) {
        final stat = entry.value;
        stat.trials++;
        List<GameResult> play(
          int first,
          Strategy a,
          Strategy b, {
          bool mirror = false,
        }) {
          stat.runs++;
          return simulate(
            games: games,
            profile: entry.key,
            first: first,
            seed: trialSeed,
            strategies: [a, b],
            mirror: mirror,
          );
        }

        void check(bool valid, String reason) {
          if (!valid)
            throw StateError('$reason: ${entry.key} $games seed=$trialSeed');
        }

        // A label swap must give the exact inverse, even for asymmetric policies.
        final reverse = play(1, Strategy.off, Strategy.early, mirror: true);
        for (final first in [0, 1]) {
          final both = play(first, Strategy.early, Strategy.early);
          final off = play(first, Strategy.off, Strategy.off);
          final early = play(first, Strategy.early, Strategy.off);
          final late = play(first, Strategy.late, Strategy.off);
          // Each side plays both policies against exactly the same opponents.
          for (final earlyTeam in [0, 1]) {
            final duel = play(
              first,
              earlyTeam == 0 ? Strategy.early : Strategy.late,
              earlyTeam == 0 ? Strategy.late : Strategy.early,
            );
            final points = duel.last.standings;
            if (points[0] == points[1]) {
              stat.strategyTies++;
            } else if (points[earlyTeam] > points[1 - earlyTeam]) {
              stat.earlyHeadToHead++;
            } else {
              stat.lateHeadToHead++;
            }
          }
          for (final results in [both, off, early, late, reverse]) {
            check(results.length == games.length, 'Incomplete tournament');
          }
          final expected = [0, 0];
          for (var i = 0; i < games.length; i++) {
            final row = both[i], plain = off[i];
            final g = stat.byGame[games[i]]!;
            final lead = (first + i) % 2;
            check(row.game == games[i] && row.first == lead, 'Schedule');
            final outcome = _winner(row.scores);
            g.played++;
            if (outcome != 0) {
              if (row.scores[lead] > row.scores[1 - lead]) {
                g.starterWins++;
              } else {
                g.otherWins++;
              }
            }
            if (outcome != _winner(plain.scores)) g.changed++;
            for (var side = 0; side < 2; side++) {
              if (first == 0) {
                final a = early[i], b = reverse[i], t = 1 - side;
                check(
                  a.scores[side] == b.scores[t] &&
                      a.standings[side] == b.standings[t] &&
                      a.spent[side] == b.spent[t] &&
                      a.rewards[side] == b.rewards[t] &&
                      a.successes[side] == b.successes[t] &&
                      a.extras[side] == b.extras[t] &&
                      a.bonuses[side] == b.bonuses[t],
                  'Label symmetry at $i',
                );
              }
              final won = row.scores[side] > row.scores[1 - side];
              expected[side] += outcome == 0
                  ? 1
                  : won
                  ? 3
                  : 0;
              check(row.standings[side] == expected[side], 'Standings at $i');
              final eligible = i < games.length - 1;
              if (eligible) g.offers++;
              check(
                row.rewards[side] == (eligible && row.successes[side] >= 2),
                'Reward at $i',
              );
              check(
                row.spent[side] == (i > 0 && both[i - 1].rewards[side]),
                'Card carry at $i',
              );
              check(
                !plain.rewards[side] &&
                    !plain.spent[side] &&
                    plain.bonuses[side] == 0,
                'Opt-out',
              );
              final bonus = row.bonuses[side];
              check(
                bonus >= 0 && bonus <= (row.spent[side] ? 1 : 0),
                'Bonus cap',
              );
              // A bonus may change Rebound eligibility, never the base outcomes.
              check(
                row.scores[side] - bonus - row.extras[side] ==
                    plain.scores[side] - plain.extras[side],
                'Random stream at $i',
              );
              if (row.spent[side]) g.spent++;
              if (row.rewards[side]) g.rewards++;
              g.bonuses += bonus;
              g.extras += row.extras[side];
            }
          }
          final finalPoints = both.last.standings;
          if (finalPoints[0] == finalPoints[1]) {
            stat.draws++;
          } else if (finalPoints[first] > finalPoints[1 - first]) {
            stat.starterWins++;
          } else {
            stat.otherWins++;
          }
          final baseline = _winner(off.last.standings);
          final withEarly = _winner(early.last.standings);
          if (baseline > 0) stat.offWins++;
          if (withEarly > 0) stat.earlyWins++;
          if (_winner(late.last.standings) > 0) stat.lateWins++;
          if (withEarly != baseline) stat.earlyChanges++;
        }
      }
    }
  }
  return reports;
}

/// Diagnostic thresholds for synthetic trials. These are not game rules.
Iterable<String> reviewFlags(ProfileStats p) sync* {
  bool gap(int a, int b, int n) => n > 0 && (a - b).abs() * 100 > n * 5;
  final starts = p.trials * 2;
  if (gap(p.earlyHeadToHead, p.lateHeadToHead, starts * 2)) yield 'timing gap';
  if (gap(p.starterWins, p.otherWins, starts)) yield 'starter gap';
  if (gap(p.earlyWins, p.offWins, starts)) yield 'early win shift';
  if (gap(p.lateWins, p.offWins, starts)) yield 'late win shift';
  for (final entry in p.byGame.entries) {
    final g = entry.value, title = entry.key;
    if (gap(g.starterWins, g.otherWins, g.played)) yield '$title starter gap';
    if (g.rewards * 10 > g.offers * 9) yield '$title frequent reward';
    if (g.rewards * 5 < g.offers) yield '$title rare reward';
    if (g.changed * 5 > g.played) yield '$title outcome shift';
  }
}

String formatReport(Map<String, ProfileStats> stats) {
  final out = StringBuffer();
  for (final entry in stats.entries) {
    final p = entry.value;
    out.writeln('Review ${entry.key} | ${reviewFlags(p).join(", ")}');
    out.writeln(
      '${entry.key} paired starts=${p.trials * 2} starter/other/draw=${p.starterWins}/${p.otherWins}/${p.draws}',
    );
    out.writeln(
      'Team A wins vs off (off/early/late)=${p.offWins}/${p.earlyWins}/${p.lateWins} early outcome changes=${p.earlyChanges}',
    );
    out.writeln(
      'Direct early/late/draw=${p.earlyHeadToHead}/${p.lateHeadToHead}/${p.strategyTies}',
    );
    out.writeln(
      'Game | played | starter wins | other wins | earned/offered | bonus/spent | outcomes changed vs off | extra points',
    );
    for (final game in p.byGame.entries) {
      final g = game.value;
      out.writeln(
        '${game.key} | ${g.played} | ${g.starterWins} | ${g.otherWins} | ${g.rewards}/${g.offers} | ${g.bonuses}/${g.spent} | ${g.changed} | ${g.extras}',
      );
    }
  }
  return out.toString();
}
