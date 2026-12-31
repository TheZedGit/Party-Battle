import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/voice/metrics.dart';

List<Trial> acceptanceRows({int hits = 43, int falseAlarms = 2}) => [
  for (var index = 0; index < 50; index++)
    Trial(true, index < hits, index < hits ? 1500 : null, true),
  for (var index = 0; index < 50; index++)
    Trial(false, index < falseAlarms, null, true),
];

void main() {
  test('counts alternate-only recoveries and false alarms', () {
    final summary = Summary(const [
      Trial(true, true, 600, true, detectedFromAlternatives: true),
      Trial(true, true, 700, true),
      Trial(false, true, 600, true, detectedFromAlternatives: true),
      Trial(false, true, 600, true),
    ]);
    expect(summary.tp, 2);
    expect(summary.fp, 2);
    expect(summary.recovered, 1);
    expect(summary.alternateFalseAlarms, 1);
    expect(summary.p95, 700);
  });

  test('splits only forbidden misses by recognition evidence', () {
    final summary = Summary(const [
      Trial(true, false, null, false),
      Trial(true, false, null, true),
      Trial(true, false, null, true, hasExpectedSpeech: true),
      Trial(true, true, 600, true, hasExpectedSpeech: true),
      Trial(false, false, null, false),
      Trial(false, false, null, true),
    ]);
    expect(summary.fn, 3);
    expect(summary.missedWithoutSpeech, 1);
    expect(summary.missedWithoutExpectedSpeech, 1);
    expect(summary.missedWithExpectedSpeech, 1);
    expect(summary.silent, 2);
    expect(summary.p95, 600);
  });

  test(
    'accepts the integer count and timing boundaries for 50 of each class',
    () {
      final summary = Summary(acceptanceRows());

      expect([summary.tp, summary.fp, summary.tn, summary.fn], [43, 2, 48, 7]);
      expect(summary.silent, 0);
      expect(summary.p95, 1500);
      expect(summary.passes, isTrue);
      expect(Summary(acceptanceRows(hits: 42)).passes, isFalse);
      expect(Summary(acceptanceRows(falseAlarms: 3)).passes, isFalse);

      final imbalanced = acceptanceRows()
        ..[49] = const Trial(false, false, null, true);
      expect(Summary(imbalanced).passes, isFalse);
      expect(Summary(acceptanceRows().take(99)).passes, isFalse);
    },
  );

  test('silence blocks acceptance and forbidden silence is a miss', () {
    final rows = acceptanceRows()..[0] = const Trial(true, true, 0, false);
    final summary = Summary(rows);

    expect([summary.tp, summary.fn, summary.silent], [42, 8, 1]);
    expect(summary.passes, isFalse);

    rows[0] = const Trial(true, true, 0, true);
    rows[99] = const Trial(false, false, null, false);
    expect(Summary(rows).passes, isFalse);
  });

  test('uses the sorted nearest rank for true positives only', () {
    final rows = [
      for (var delay = 19; delay >= 0; delay--) Trial(true, true, delay, true),
      const Trial(false, true, 5000, true),
      const Trial(true, false, null, true),
    ];

    expect(Summary(rows).p95, 18);

    final slow = acceptanceRows();
    for (var index = 0; index < 3; index++) {
      slow[index] = const Trial(true, true, 1501, true);
    }
    expect(Summary(slow).p95, 1501);
    expect(Summary(slow).passes, isFalse);
  });

  test('requires a valid timing for every hit and at least one hit', () {
    expect(Summary(acceptanceRows(hits: 0)).p95, isNull);
    for (final timing in [null, -1]) {
      final rows = acceptanceRows()..[0] = Trial(true, true, timing, true);
      final summary = Summary(rows);

      expect(summary.tp, 43);
      expect(summary.p95, isNull);
      expect(summary.passes, isFalse);
    }
  });
}
