class Trial {
  const Trial(
    this.forbidden,
    this.detected,
    this.delayMs,
    this.hasSpeech, {
    this.hasExpectedSpeech = false,
    this.detectedFromAlternatives = false,
  });

  final bool forbidden;
  final bool detected;
  final int? delayMs;
  final bool hasSpeech;
  final bool hasExpectedSpeech;
  final bool detectedFromAlternatives;
}

class Summary {
  Summary(Iterable<Trial> rows) {
    final delays = <int>[];
    for (final row in rows) {
      if (!row.hasSpeech) _silent++;
      if (row.forbidden) {
        if (row.detected && row.hasSpeech) {
          _tp++;
          if (row.detectedFromAlternatives) _recovered++;
          final delay = row.delayMs;
          if (delay != null && delay >= 0) delays.add(delay);
        } else {
          if (!row.hasSpeech) {
            _missedWithoutSpeech++;
          } else if (row.hasExpectedSpeech) {
            _missedWithExpectedSpeech++;
          } else {
            _missedWithoutExpectedSpeech++;
          }
        }
      } else if (row.detected) {
        _fp++;
        if (row.detectedFromAlternatives) _alternateFalseAlarms++;
      } else {
        _tn++;
      }
    }

    if (delays.isNotEmpty && delays.length == _tp) {
      delays.sort();
      final rank = (95 * delays.length + 99) ~/ 100;
      _p95 = delays[rank - 1];
    }
  }

  int _tp = 0;
  int _recovered = 0;
  int _fp = 0;
  int _alternateFalseAlarms = 0;
  int _tn = 0;
  int _missedWithoutSpeech = 0;
  int _missedWithoutExpectedSpeech = 0;
  int _missedWithExpectedSpeech = 0;
  int _silent = 0;
  int? _p95;

  int get tp => _tp;
  int get recovered => _recovered;
  int get fp => _fp;
  int get alternateFalseAlarms => _alternateFalseAlarms;
  int get tn => _tn;
  int get fn =>
      missedWithoutSpeech +
      missedWithoutExpectedSpeech +
      missedWithExpectedSpeech;
  int get missedWithoutSpeech => _missedWithoutSpeech;
  int get missedWithoutExpectedSpeech => _missedWithoutExpectedSpeech;
  int get missedWithExpectedSpeech => _missedWithExpectedSpeech;
  int get silent => _silent;
  int? get p95 => _p95;

  bool get passes {
    final forbidden = tp + fn;
    final allowed = fp + tn;
    final delay = p95;
    return forbidden == 50 &&
        allowed == 50 &&
        silent == 0 &&
        tp * 100 >= 85 * forbidden &&
        fp * 100 <= 5 * allowed &&
        delay != null &&
        delay <= 1500;
  }
}
