import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum _MicState { idle, starting, listening, unavailable }

class JudgePanel extends StatefulWidget {
  const JudgePanel({
    super.key,
    required this.card,
    required this.words,
    required this.seconds,
    this.leaseRemaining,
  });

  final String card;
  final List<String> words;
  final int seconds;
  final Duration Function()? leaseRemaining;

  @override
  State<JudgePanel> createState() => _JudgePanelState();
}

class _JudgePanelState extends State<JudgePanel> with WidgetsBindingObserver {
  static const _channel = MethodChannel('party_battle/judge');
  static int _sequence = 0;
  static Future<bool>? _teardown;
  static String? _stoppingId;
  static _JudgePanelState? _owner;

  _MicState _mic = _MicState.idle;
  String? _id;
  String? _match;
  Timer? _deadline;
  Timer? _leaseDeadline;
  bool _requestedNativeStart = false;

  static final _greekAccents = <String, String>{
    'ά': 'α',
    'έ': 'ε',
    'ή': 'η',
    'ί': 'ι',
    'ϊ': 'ι',
    'ΐ': 'ι',
    'ό': 'ο',
    'ύ': 'υ',
    'ϋ': 'υ',
    'ΰ': 'υ',
    'ώ': 'ω',
    'ς': 'σ',
  };
  static final _marks = RegExp(r'\p{M}+', unicode: true);
  static final _delimiters = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  static String _normalize(String input) => input
      .toLowerCase()
      .replaceAll(_marks, '')
      .split('')
      .map((letter) => _greekAccents[letter] ?? letter)
      .join()
      .replaceAll(_delimiters, ' ')
      .trim();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  static Future<dynamic> _onNativeCall(MethodCall call) async {
    final owner = _owner;
    final args = call.arguments;
    if (owner == null || args is! Map || args['id'] != owner._id) return;
    if (call.method == 'ended') {
      owner._stop(unavailable: owner._mic == _MicState.starting);
      return;
    }
    final text = args['text'];
    if (call.method != 'text' || text is! String || owner._match != null) {
      return;
    }
    final normalized = ' ${_normalize(text)} ';
    for (final word in owner.widget.words) {
      final candidate = _normalize(word);
      if (candidate.isNotEmpty && normalized.contains(' $candidate ')) {
        owner.setState(() => owner._match = word);
        break;
      }
    }
  }

  Future<bool> _invoke(String method, String id, [int? ms]) async {
    try {
      int? deadline;
      if (ms != null && widget.leaseRemaining != null) {
        // Sample before reading remaining time. Delay in either direction
        // can only shorten this grant, never move its native expiry later.
        final sample = await _channel.invokeMethod<int>('uptime');
        if (_id != id || sample == null) return false;
        ms = math.min(ms, _availableMillis());
        if (ms <= 0) return false;
        deadline = sample + ms;
      }
      return await _channel.invokeMethod<bool>(method, {
            'id': id,
            if (ms != null) 'ms': ms,
            if (deadline != null) 'deadline': deadline,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  int _availableMillis() {
    final roundMs = widget.seconds * 1000;
    final lease = widget.leaseRemaining?.call();
    return lease == null ? roundMs : math.min(roundMs, lease.inMilliseconds);
  }

  Future<void> _start() async {
    if (_id != null || _availableMillis() <= 0) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    _owner?._stop();
    final id = 'judge-${++_sequence}';
    _id = id;
    _owner = this;
    _channel.setMethodCallHandler(_onNativeCall);
    setState(() {
      _match = null;
      _mic = _MicState.starting;
    });
    final pendingTeardown = _teardown;
    var ready = pendingTeardown == null || await pendingTeardown;
    if (_id != id) return;
    final previous = _stoppingId;
    if (!ready && previous != null) {
      ready = await _stopNative(previous);
    }
    if (_id != id) return;
    final ms = _availableMillis();
    if (!ready || ms <= 0) {
      _stop(unavailable: !ready);
      return;
    }
    _deadline = Timer(Duration(seconds: widget.seconds), _stop);
    if (widget.leaseRemaining != null) _armLease(ms);
    _requestedNativeStart = true;
    final started = await _invoke('start', id, ms);
    if (_id != id) return;
    if (!started) {
      _stop(unavailable: true, nativeAlreadyStopped: true);
      return;
    }
    setState(() => _mic = _MicState.listening);
  }

  void _armLease(int ms) {
    _leaseDeadline?.cancel();
    _leaseDeadline = Timer(Duration(milliseconds: ms), _stop);
  }

  Future<bool> _stopNative(String id) {
    _stoppingId = id;
    final pending = _invoke('stop', id);
    _teardown = pending;
    unawaited(
      pending.then((stopped) {
        if (stopped && _teardown == pending) {
          _teardown = null;
          _stoppingId = null;
        }
      }),
    );
    return pending;
  }

  void _stop({
    bool unavailable = false,
    bool disposing = false,
    bool nativeAlreadyStopped = false,
  }) {
    final id = _id;
    _id = null;
    if (_owner == this) _owner = null;
    _deadline?.cancel();
    _leaseDeadline?.cancel();
    if (id != null && _requestedNativeStart && !nativeAlreadyStopped) {
      unawaited(_stopNative(id));
    }
    _requestedNativeStart = false;
    if (!disposing) {
      setState(
        () => _mic = unavailable ? _MicState.unavailable : _MicState.idle,
      );
    }
  }

  @override
  void didUpdateWidget(covariant JudgePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card != widget.card) {
      _match = null;
      _stop();
      return;
    }
    final id = _id;
    if (id == null) return;
    final ms = _availableMillis();
    if (ms <= 0) {
      _stop();
    } else if (widget.leaseRemaining != null && _requestedNativeStart) {
      _armLease(ms);
      unawaited(_renew(id, ms));
    }
  }

  Future<void> _renew(String id, int ms) async {
    final renewed = await _invoke('renew', id, ms);
    if (!renewed && _id == id) _stop(unavailable: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _id != null) _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop(disposing: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          const Text('Smart Judge'),
          if (_id != null) ...[
            Text(
              _mic == _MicState.starting
                  ? 'Ενεργοποίηση μικροφώνου…'
                  : 'Το μικρόφωνο ακούει',
            ),
            TextButton(
              onPressed: _stop,
              child: const Text('Διακοπή μικροφώνου'),
            ),
          ] else
            TextButton(
              onPressed: widget.seconds > 0 ? _start : null,
              child: const Text('Έναρξη μικροφώνου'),
            ),
        ],
      ),
      if (_mic == _MicState.unavailable)
        const Text('Χειροκίνητος έλεγχος: το μικρόφωνο δεν είναι διαθέσιμο.'),
      if (_match case final word?) Text('Εντοπίστηκε: $word'),
    ],
  );
}
