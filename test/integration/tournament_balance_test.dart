import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import '../../tool/balance_report.dart';

void main() {
  test('Every 3–5 game selection runs paired trials in every profile', () {
    final report = runBalance(seed: 531, repeats: 2);
    expect(report.keys, unorderedEquals(catalogProfiles));
    for (final stats in report.values) {
      expect(stats.trials, (56 + 70 + 56) * 2);
      expect(
        stats.earlyHeadToHead + stats.lateHeadToHead + stats.strategyTies,
        stats.trials * 4,
      );
      expect(stats.runs, stats.trials * 13);
      expect(stats.byGame.keys, unorderedEquals(titles));
      expect(
        stats.starterWins + stats.otherWins + stats.draws,
        stats.trials * 2,
      );
      for (final game in stats.byGame.values) {
        expect(game.played, 364);
        expect(game.spent, greaterThan(0));
        expect(game.spent, lessThanOrEqualTo(game.played * 2));
        expect(game.bonuses, lessThanOrEqualTo(game.spent));
        expect(game.changed, lessThanOrEqualTo(game.bonuses));
        expect(game.rewards, lessThanOrEqualTo(game.offers));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Published seed reproduces every comparison', () {
    String replay(int seed) => formatReport(runBalance(seed: seed, repeats: 1));
    expect(replay(17), replay(17));
    expect(replay(17), isNot(replay(18)));
  });
}
