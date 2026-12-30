import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/round_rules.dart';

void main() {
  const openingOrders = {
    'Wordplay': 'ABBA',
    'Head Guess': 'ABBA',
    'Charades': 'ABBAAB',
    'Ten Seconds': 'ABBABAAB',
    'Rank It': 'ABBABAAB',
    'Popular Answer': 'ABBA',
    'Word Rush': 'ABAB',
    'Rapid Quiz': 'ABBABBB',
  };

  for (final entry in openingOrders.entries) {
    test('${entry.key} attempt count and order for either starting team', () {
      expect(attemptCount(entry.key), entry.value.length);
      for (final first in [0, 1]) {
        final expected = [
          for (final side in entry.value.split(''))
            side == 'A' ? first : 1 - first,
        ];
        expect([
          for (var i = 0; i < expected.length; i++)
            attemptLead(entry.key, first, i),
        ], expected);
        expect(
          [
            for (var i = 0; i < expected.length; i++)
              if (sharedAttempt(entry.key, i)) i,
          ],
          switch (entry.key) {
            'Word Rush' => [0, 1, 2, 3],
            'Rapid Quiz' => [4, 5, 6],
            _ => [],
          },
        );
      }
    });
  }

  test('rebound requires a scoreless attempt and a trailing opponent', () {
    expect(offersRebound(0, 0, [3, 2]), isTrue);
    expect(offersRebound(1, 0, [2, 3]), isTrue);
    expect(offersRebound(0, 0, [2, 2]), isFalse);
    expect(offersRebound(0, 0, [2, 3]), isFalse);
    expect(offersRebound(0, 2, [3, 2]), isFalse);
  });

  test('quiz values ramp by attempt pair or rapid-fire streak', () {
    expect(
      [for (var i = 0; i < 8; i++) quizValue('Rank It', i, 0)],
      [1, 1, 2, 2, 3, 3, 4, 4],
    );
    expect(
      [
        for (var streak = 0; streak < 3; streak++)
          quizValue('Rapid Quiz', 3, streak),
      ],
      [1, 2, 3],
    );
    expect(
      [for (var i = 4; i < 7; i++) quizValue('Rapid Quiz', i, 0)],
      [2, 2, 2],
    );
  });

  test('action values cover ordinary attempts and rebounds', () {
    expect(actionValue('Head Guess', false), 1);
    expect(actionValue('Charades', false), 2);
    expect(actionValue('Ten Seconds', false), 2);
    expect(actionValue('Ten Seconds', true), 1);
  });
}
