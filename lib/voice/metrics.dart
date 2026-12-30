class Trial {
  const Trial(this.forbidden, this.detected, this.delayMs, this.hasSpeech);

  final bool forbidden;
  final bool detected;
  final int? delayMs;
  final bool hasSpeech;
}

class Summary {
  Summary(Iterable<Trial> rows) {
    final delays = <int>[];
    for (final row in rows) {
      if (!row.hasSpeech) _silent++;
      if (row.forbidden) {
        if (row.detected && row.hasSpeech) {
          _tp++;
          final delay = row.delayMs;
          if (delay != null && delay >= 0) delays.add(delay);
        } else {
          _fn++;
        }
      } else if (row.detected) {
        _fp++;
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
  int _fp = 0;
  int _tn = 0;
  int _fn = 0;
  int _silent = 0;
  int? _p95;

  int get tp => _tp;
  int get fp => _fp;
  int get tn => _tn;
  int get fn => _fn;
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
