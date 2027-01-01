import 'dart:math';

import 'package:party_battle/round_rules.dart';
import 'package:party_battle/tournament.dart';

enum Strategy { off, early, late }

class GameResult {
  GameResult._({
    required this.game,
    required this.first,
    required List<int> scores,
    required this.standings,
    required List<int> bonuses,
    required this.rewards,
    required List<bool> spent,
    required List<int> successes,
    required List<int> extras,
  }) : scores = List.unmodifiable(scores),
       bonuses = List.unmodifiable(bonuses),
       spent = List.unmodifiable(spent),
       successes = List.unmodifiable(successes),
       extras = List.unmodifiable(extras);

  final String game;
  final int first;
  final List<int> scores, standings, bonuses, successes, extras;
  final List<bool> rewards, spent;
}

List<GameResult> simulate({
  required List<String> games,
  required String profile,
  required int first,
  required int seed,
  required List<Strategy> strategies,
  bool mirror = false,
}) {
  if (strategies.length != 2)
    throw ArgumentError.value(strategies, 'strategies');
  final tournament = Tournament(
    games: games,
    profile: profile,
    teams: const ['A', 'B'],
    players: const [
      ['A1', 'A2'],
      ['B1', 'B2'],
    ],
    first: first,
  );
  final model = _Model(profile, seed, mirror);
  final results = <GameResult>[];
  for (final game in tournament.games) {
    final lead = tournament.first;
    final count = attemptCount(game);
    final owners = [
      for (var attempt = 0; attempt < count; attempt++)
        if (sharedAttempt(game, attempt))
          [0, 1]
        else
          [attemptLead(game, lead, attempt)],
    ];
    final spendOn = [
      for (var team = 0; team < 2; team++)
        switch (strategies[team]) {
          Strategy.off => -1,
          Strategy.early => owners.indexWhere((teams) => teams.contains(team)),
          Strategy.late => owners.lastIndexWhere(
            (teams) => teams.contains(team),
          ),
        },
    ];
    final scores = [0, 0];
    final bonuses = [0, 0];
    final successes = [0, 0];
    final extras = [0, 0];
    final spent = [false, false];
    tournament.begin([
      for (final strategy in strategies) strategy != Strategy.off,
    ]);
    for (var attempt = 0; attempt < count; attempt++) {
      for (final team in owners[attempt]) {
        final use = spendOn[team] == attempt;
        if (tournament.commit(attempt, team, use) && use) spent[team] = true;
      }
      final (base, extra) = model.play(game, lead, attempt, scores);
      for (final team in owners[attempt]) {
        if (base[team] > 0) successes[team]++;
        final bonus = tournament.settle(attempt, team, base[team]);
        scores[team] += base[team] + bonus;
        bonuses[team] += bonus;
      }
      for (var team = 0; team < 2; team++) {
        scores[team] += extra[team];
        extras[team] += extra[team];
      }
    }
    tournament.complete(scores);
    results.add(
      GameResult._(
        game: game,
        first: lead,
        scores: scores,
        standings: tournament.standings,
        bonuses: bonuses,
        rewards: tournament.cards,
        spent: spent,
        successes: successes,
        extras: extras,
      ),
    );
    tournament.advance();
  }
  return List.unmodifiable(results);
}

/// Assumptions for equally skilled teams, using synthetic probabilities.
/// Difficulty index is Casual = 0, Standard = 1, Competitive = 2.
class _Model {
  _Model(String profile, this.seed, this.mirror)
    : difficulty = const ['Casual', 'Standard', 'Competitive'].indexOf(profile);

  final int seed, difficulty;
  final bool mirror;

  (List<int>, List<int>) play(
    String game,
    int first,
    int attempt,
    List<int> scores,
  ) {
    // Paired solo attempts use the same ordinal for each team even when
    // the opening team changes. Shared attempts each have their own ordinal.
    final shared = sharedAttempt(game, attempt);
    final ordinal = shared ? attempt : attempt ~/ 2;
    var attemptSeed = seed & 0x7fffffff;
    for (final part in [...game.codeUnits, ordinal]) {
      attemptSeed = (attemptSeed * 31 + part) & 0x7fffffff;
    }
    double draw(int team, int slot) => Random(
      attemptSeed ^
          ((mirror ? 1 - team : team) + 1) * 65537 ^
          (slot + 1) * 1000003,
    ).nextDouble();
    bool hit(int team, int slot, double chance) => draw(team, slot) < chance;

    final lead = attemptLead(game, first, attempt);
    final other = 1 - lead;
    final base = [0, 0];
    final extra = [0, 0];

    switch (game) {
      case 'Rapid Quiz':
        if (shared) {
          // 10 seconds to buzz, then 5 seconds to answer. Continuous reaction
          // times omit network arrival quantization. Use the shared lead as a
          // fallback if the generated times match exactly.
          final buzzA = 1 + draw(0, 0) * (10 + difficulty);
          final buzzB = 1 + draw(1, 0) * (10 + difficulty);
          final winner = buzzA == buzzB ? lead : (buzzA < buzzB ? 0 : 1);
          if (min(buzzA, buzzB) < 10 &&
              hit(winner, 1, .77 - .11 * difficulty)) {
            base[winner] = quizValue(game, attempt, 0);
          }
        } else {
          var streak = 0;
          for (var question = 0; question < 3; question++) {
            // Success within 10 seconds decreases with both topic rarity and level.
            if (hit(lead, question, .88 - .09 * difficulty - .16 * streak)) {
              base[lead] += quizValue(game, attempt, streak);
              streak++;
            } else {
              streak = 0;
            }
          }
        }
      case 'Rank It':
        final value = quizValue(game, attempt, 0);
        // Assumed chance of a complete order of 3–6 items, not yet measured
        // with the longer team discussion.
        if (hit(lead, 0, .91 - .13 * difficulty - .16 * (value - 1))) {
          base[lead] = value;
        }
      case 'Ten Seconds':
        // Chance of finding three distinct answers in 10 seconds.
        final earned = hit(lead, 0, .79 - .15 * difficulty) ? actionValue() : 0;
        base[lead] = earned;
        // The extra answer takes place after a miss with the opponent behind.
        if (offersRebound(lead, earned, scores) &&
            hit(other, 100, .67 - .13 * difficulty)) {
          extra[other] = actionValue(half: true);
        }
      case 'Charades':
        const variants = [
          [0, 0, 1],
          [0, 2, 1],
          [1, 2, 2],
        ];
        final variant = variants[difficulty][attempt ~/ 2];
        // Classic, Modifier, Plot Twist. The main action can be guessed
        // throughout the 45 seconds. The twist is available for the last 30.
        final acted = hit(
          lead,
          0,
          const [.86, .73, .78][variant] - .04 * difficulty,
        );
        if (acted && (variant != 2 || hit(lead, 1, .74 - .05 * difficulty))) {
          base[lead] = actionValue();
        }
      case 'Head Guess':
        // A card takes several yes or no questions. Some need the one word.
        final alone = .58 - .10 * difficulty;
        var seconds = 90;
        for (var card = 0; ; card++) {
          final slot = card * 2;
          seconds -= 12 + 4 * difficulty + (draw(lead, slot) * 16).floor();
          if (seconds <= 0) break;
          final outcome = draw(lead, slot + 1);
          if (outcome < alone + .24) {
            base[lead] += actionValue(half: outcome >= alone);
          }
        }
      case 'Wordplay':
        // Choose a fixed level for the whole turn from equally likely levels.
        final level = 1 + (draw(lead, 0) * 3).floor();
        final minimum = 4 + difficulty + (level - 1);
        final chance = .82 - .09 * difficulty - .12 * (level - 1);
        var seconds = 60;
        var passes = 0;
        for (var card = 0; seconds > 0; card++) {
          final slot = 1 + card * 2;
          seconds -= minimum + (draw(lead, slot) * 7).floor();
          if (seconds <= 0) break;
          final outcome = draw(lead, slot + 1);
          if (outcome < chance) {
            base[lead] += level;
          } else if (outcome >= chance + .08 && ++passes > 2) {
            // Violations occupy the .08 band above success. Other misses pass.
            seconds -= 3;
          }
        }
      case 'Word Rush':
        var accepted = 0;
        // Five 5-second opportunities each. Scarcer unused answers reduce
        // the probability of success after each accepted word.
        for (var turn = 0; turn < 10; turn++) {
          final team = (lead + turn) % 2;
          if (hit(team, turn ~/ 2, .92 - .13 * difficulty - .039 * accepted)) {
            base[team]++;
            accepted++;
          }
        }
      case 'Popular Answer':
        final hidden = [5, 4, 3, 2, 1];
        // Each guess has 10 seconds. Higher-ranked rows are easier to name.
        for (var guess = 0; hidden.isNotEmpty; guess++) {
          if (!hit(lead, guess * 2, .93 - .12 * difficulty - .14 * guess)) {
            if (hit(other, 100, .59 - .10 * difficulty - .06 * guess)) {
              extra[other] = _surveyPoints(hidden, draw(other, 101));
            }
            break;
          }
          hidden.remove(_surveyPoints(hidden, draw(lead, guess * 2 + 1)));
        }
        base[lead] = 15 - hidden.fold(0, (total, points) => total + points);
      default:
        throw ArgumentError.value(game, 'game');
    }
    return (base, extra);
  }

  int _surveyPoints(List<int> hidden, double draw) {
    var ticket = (draw * hidden.reduce((a, b) => a + b)).floor();
    for (final points in hidden) {
      ticket -= points;
      if (ticket < 0) return points;
    }
    throw StateError('Expected a hidden survey answer');
  }
}
