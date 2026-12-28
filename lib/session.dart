import 'dart:async';
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import 'settings.dart';

typedef RowData = Map<String, dynamic>;

class Session {
  final String game, profile;
  final List<String> teams;
  final List<List<String>> players;
  final List<RowData> cards;
  final int first;
  final void Function(List<int>) finish;
  final void Function(RowData) seen;
  final RowData? resume;
  final void Function(RowData)? checkpoint;
  const Session({
    this.resume,
    this.checkpoint,
    required this.game,
    required this.profile,
    required this.teams,
    required this.players,
    required this.cards,
    required this.first,
    required this.finish,
    required this.seen,
  });
}

mixin RoundClock<T extends StatefulWidget> on State<T> {
  int seconds = 0;
  int _duration = 0;
  bool _active = true;
  final _watch = clock.stopwatch();
  Timer? _timer;
  VoidCallback? _expired;
  bool _warningPending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = TickerMode.valuesOf(context).enabled;
    if (!_active) {
      _watch.stop();
      _timer?.cancel();
    } else if (_expired != null && !_watch.isRunning) {
      _run();
    }
  }

  void _run() {
    _watch.start();
    _warnIfDue();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final left = (_duration - _watch.elapsed.inSeconds).clamp(0, _duration);
      if (left == seconds) return;
      setState(() => seconds = left);
      _warnIfDue();
      if (left == 0) {
        final callback = _expired;
        stopClock();
        callback?.call();
      }
    });
  }

  void _warnIfDue() {
    if (!_warningPending || seconds <= 0 || seconds > 5) return;
    _warningPending = false;
    playCue(context, GameCue.warning);
  }

  void startClock(int duration, VoidCallback onTimeout, {bool warn = false}) {
    assert(duration > 0);
    stopClock();
    _watch.reset();
    _duration = duration;
    _expired = onTimeout;
    _warningPending = warn;
    setState(() => seconds = duration);
    if (_active) _run();
  }

  void stopClock() {
    _timer?.cancel();
    _watch.stop();
    _expired = null;
  }

  @override
  void dispose() {
    stopClock();
    super.dispose();
  }
}
