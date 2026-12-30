import 'package:flutter_test/flutter_test.dart';
import '../tool/balance_report.dart';

void main() {
  test(
    'Review flags use all starts, distinguish effect from usage and handle empty samples',
    () {
      final p = ProfileStats()
        ..trials = 50
        ..starterWins = 42
        ..otherWins = 37
        ..offWins = 40
        ..earlyWins = 45
        ..lateWins = 35;
      final g = p.byGame['Rank It']!
        ..played = 100
        ..starterWins = 29
        ..otherWins = 34
        ..offers = 100
        ..rewards = 90
        ..spent = 99
        ..bonuses = 90
        ..changed = 20;
      expect(reviewFlags(p), isEmpty);
      p.starterWins++;
      p.earlyWins++;
      p.lateWins--;
      g.otherWins++;
      g.rewards++;
      g.changed++;
      expect(
        reviewFlags(p),
        unorderedEquals([
          'starter gap',
          'early win shift',
          'late win shift',
          'Rank It starter gap',
          'Rank It frequent reward',
          'Rank It outcome shift',
        ]),
      );
      g.rewards = 19;
      expect(reviewFlags(p), contains('Rank It rare reward'));
      expect(reviewFlags(ProfileStats()), isEmpty);
    },
  );
  test('Invalid sample count is rejected', () {
    expect(() => runBalance(seed: 1, repeats: 0), throwsArgumentError);
  });
}
