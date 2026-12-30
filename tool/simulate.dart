// Run via flutter test tool/simulate.dart --reporter expanded.
// The Flutter test runtime loads the very same Tournament used by the app.
import 'package:flutter_test/flutter_test.dart';
import 'balance_report.dart';

void main() {
  const repeats = int.fromEnvironment('REPEATS', defaultValue: 20);
  const seed = int.fromEnvironment('SEED', defaultValue: 531);
  test('Tournament balance report', () {
    final report = runBalance(seed: seed, repeats: repeats);
    final trials = report.values.fold<int>(0, (n, p) => n + p.trials);
    final runs = report.values.fold<int>(0, (n, p) => n + p.runs);
    expect(trials, 182 * 3 * repeats);
    // ignore: avoid_print
    print(
      'Synthetic seed=$seed repeats=$repeats trials=$trials tournaments=$runs\n${formatReport(report)}',
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
