import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'judge_rules.dart';
import 'wordplay_hypotheses.dart';

enum _MicState { idle, starting, listening, unavailable }

class JudgePanel extends StatefulWidget {
  const JudgePanel({
    super.key,
    required this.card,
    required this.words,
    required this.seconds,
    this.leaseRemaining,
    this.game = 'Wordplay',
    this.onCandidate,
    this.previous,
    this.onWord,
    this.compact = false,
    this.turn,
  });

  static bool get awaitingPermission =>
      _JudgePanelState._owner?._checkingPermission ?? false;

  /// Forgets a microphone that was opened for any other turn.
  static void enterTurn(Object? turn) {
    if (_JudgePanelState._openTurn != turn) _JudgePanelState._openTurn = null;
  }

  final bool compact;
  final String card;
  final List<String> words;
  final int seconds;
  final Duration Function()? leaseRemaining;
  final String game;
  final ValueChanged<String>? onCandidate;
  final Set<String>? previous;
  final ValueChanged<String>? onWord;

  /// The turn this card belongs to. Opening the microphone once covers every
  /// card of the same turn. A steal or a rebound is a turn of the other team.
  final Object? turn;

  @override
  State<JudgePanel> createState() => _JudgePanelState();
}

/// Leaving the app closes the microphone for the turn, also while no card is
/// in play. Coming back never starts a recording without a new press.
class _LeaveWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive) {
      JudgePanel.enterTurn(null);
    }
  }
}

class _JudgePanelState extends State<JudgePanel> with WidgetsBindingObserver {
  static const _channel = MethodChannel('party_battle/judge');
  static int _sequence = 0;
  static Future<bool>? _teardown;
  static String? _stoppingId;
  static _JudgePanelState? _owner;

  /// The turn whose microphone was opened. It records only while a card is in
  /// play, never while the judge reads a question or an answer aloud.
  static Object? _openTurn;
  static _LeaveWatcher? _leaving;
  static final _letter = RegExp(r'\p{L}', unicode: true);

  _MicState _mic = _MicState.idle;
  String? _id;
  String? _match;
  bool _speechDetected = false;
  String? _candidate;
  String? _confirmedCandidate;
  final _previousExamples = <String>{};
  Set<String> _activeExamples = {};
  Timer? _deadline;
  Timer? _leaseDeadline;
  bool _checkingPermission = false;
  Completer<void>? _visible;
  bool _enabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    _continueWhenVisible();
  }

  void _continueWhenVisible() {
    if (!_enabled ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    _visible?.complete();
    _visible = null;
  }

  bool _requestedNativeStart = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    JudgePanel.enterTurn(widget.turn);
    _reopen();
  }

  /// A new session per card, so late text cannot match the next card.
  void _reopen() {
    if (_openTurn == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _openTurn != null && _openTurn == widget.turn) _start();
    });
  }

  static Future<dynamic> _onNativeCall(MethodCall call) async {
    final owner = _owner;
    final args = call.arguments;
    if (owner == null ||
        owner._id == null ||
        args is! Map ||
        args['id'] != owner._id) {
      return;
    }
    if (call.method == 'ended') {
      owner._stop(unavailable: owner._mic == _MicState.starting);
      return;
    }
    final text = args['text'];
    if (call.method == 'text' &&
        text is String &&
        owner._availableMillis() > 0) {
      owner._acceptText(text, segment: args['segment'] == true);
    }
  }

  void _acceptText(String text, {required bool segment}) {
    final normalized = normalizeSpeech(text);
    switch (widget.game) {
      case 'Wordplay':
        if (_match != null) return;
        final match = matchWordplayText(text, widget.words);
        if (match != null) setState(() => _match = match);
      case 'Head Guess':
        _updateDetected(matchingSpeechExamples(text, widget.words).isNotEmpty);
      case 'Rapid Quiz':
        _updateDetected(matchesQuizAnswer(text, widget.words));
      case 'Ten Seconds':
        final examples = countableSpeechExamples(text, widget.words);
        setState(() {
          if (segment) {
            _previousExamples.addAll(examples);
            _activeExamples = {};
          } else {
            _activeExamples = examples;
          }
        });
      case 'Charades':
        if (!_speechDetected && normalized.isNotEmpty) {
          setState(() => _speechDetected = true);
        }
      case 'Word Rush':
        if (normalized.isEmpty) return;
        final word = latestRushCandidate(normalized, widget.words.skip(1));
        if (word == _candidate) return;
        setState(() => _candidate = word);
        widget.onWord?.call(word);
      case 'Popular Answer':
        if (normalized.isEmpty || normalized == _confirmedCandidate) {
          if (_candidate != null) setState(() => _candidate = null);
          return;
        }
        setState(() => _candidate = text.trim());
    }
  }

  void _updateDetected(bool detected) {
    if (_speechDetected != detected) setState(() => _speechDetected = detected);
  }

  void _confirmCandidate() {
    final candidate = _candidate;
    if (candidate == null || widget.onCandidate == null) return;
    setState(() {
      _confirmedCandidate = normalizeSpeech(candidate);
      _candidate = null;
    });
    widget.onCandidate!(candidate);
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
    _openTurn = widget.turn;
    if (_leaving == null) {
      WidgetsBinding.instance.addObserver(_leaving = _LeaveWatcher());
    }
    _owner = this;
    _channel.setMethodCallHandler(_onNativeCall);
    setState(() {
      _match = null;
      _speechDetected = false;
      _candidate = null;
      _confirmedCandidate = null;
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
    // The operating system may cover the round while asking for permission.
    // No recorder is open. Wait for the player to reveal the same card again.
    if (ready) {
      _checkingPermission = true;
      final allowed = await _invoke('permission', id);
      if (_id != id) return;
      if (!allowed) {
        _stop(unavailable: true);
        return;
      }
      while (!_enabled ||
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.inactive) {
        _visible = Completer<void>();
        await _visible!.future;
        if (_id != id) return;
      }
      _checkingPermission = false;
    }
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
    if (unavailable) _openTurn = null;
    _checkingPermission = false;
    _visible?.complete();
    _visible = null;
    if (_owner == this) _owner = null;
    _deadline?.cancel();
    _leaseDeadline?.cancel();
    _previousExamples.addAll(_activeExamples);
    _activeExamples = {};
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

  void _close() {
    _openTurn = null;
    _stop();
  }

  @override
  void didUpdateWidget(covariant JudgePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    JudgePanel.enterTurn(widget.turn);
    if (oldWidget.card != widget.card || oldWidget.game != widget.game) {
      _match = null;
      _speechDetected = false;
      _candidate = null;
      _confirmedCandidate = null;
      _previousExamples.clear();
      _activeExamples = {};
      _stop();
      _reopen();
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
    if (state == AppLifecycleState.resumed) {
      _continueWhenVisible();
      return;
    }
    if (state == AppLifecycleState.inactive && _checkingPermission) return;
    if (widget.game == 'Popular Answer' && _candidate != null) {
      setState(() => _candidate = null);
    }
    if (_id != null) _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop(disposing: true);
    super.dispose();
  }

  List<Widget> _hints() {
    switch (widget.game) {
      case 'Head Guess':
        return [if (_speechDetected) const Text('Αναγνωρίστηκε η λέξη.')];
      case 'Rapid Quiz':
        return [
          if (_speechDetected) const Text('Αναγνωρίστηκε αποδεκτή απάντηση.'),
        ];
      case 'Ten Seconds':
        final count = _previousExamples.union(_activeExamples).length;
        return [
          Text('Γνωστά παραδείγματα: $count'),
          const Text('Η αναγνώριση καλύπτει μόνο τα παραδείγματα της κάρτας.'),
        ];
      case 'Charades':
        return [if (_speechDetected) const Text('Ανιχνεύτηκε ομιλία.')];
      case 'Word Rush':
        final minimum = int.tryParse(widget.words.firstOrNull ?? '');
        final word = _candidate;
        final length = word == null ? 0 : _letter.allMatches(word).length;
        final isExample =
            word != null &&
            widget.words.skip(1).map(normalizeSpeech).contains(word);
        return [
          if (minimum != null && minimum > 0)
            Text('Ελάχιστο μήκος: $minimum γράμματα'),
          if (word != null)
            Text(
              [
                if (minimum != null && length < minimum) 'Μικρό μήκος',
                if (widget.previous?.contains(word) ?? false) 'Επανάληψη',
                isExample ? 'Γνωστό παράδειγμα' : 'Εκτός γνωστών παραδειγμάτων',
              ].join(' · '),
            ),
        ];
      case 'Popular Answer':
        return [
          if (_candidate case final candidate?) ...[
            Text(candidate, maxLines: 2, overflow: TextOverflow.ellipsis),
            TextButton(
              onPressed: widget.onCandidate == null ? null : _confirmCandidate,
              child: const Text('Χρήση πρότασης'),
            ),
          ],
        ];
      default:
        return [if (_match case final word?) Text('Εντοπίστηκε: $word')];
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      LayoutBuilder(
        builder: (context, box) {
          if (widget.compact &&
              _mic == _MicState.idle &&
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(296)) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: widget.seconds > 0 ? _start : null,
                icon: const Icon(Icons.mic_none, size: 16),
                label: const Text('Έναρξη μικροφώνου'),
              ),
            );
          }
          if (box.maxWidth < MediaQuery.textScalerOf(context).scale(296)) {
            final listening = _id != null;
            final label = listening
                ? 'Διακοπή μικροφώνου'
                : 'Έναρξη μικροφώνου';
            return Row(
              children: [
                IconButton.filledTonal(
                  tooltip: label,
                  onPressed: listening
                      ? _close
                      : widget.seconds > 0
                      ? _start
                      : null,
                  icon: Icon(
                    listening ? Icons.stop_rounded : Icons.mic_none_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    !listening
                        ? 'Smart Judge'
                        : _mic == _MicState.starting
                        ? 'Ενεργοποίηση…'
                        : 'Το μικρόφωνο ακούει',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          }
          return Wrap(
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
                  onPressed: _close,
                  child: const Text('Διακοπή μικροφώνου'),
                ),
              ] else
                TextButton(
                  onPressed: widget.seconds > 0 ? _start : null,
                  child: const Text('Έναρξη μικροφώνου'),
                ),
            ],
          );
        },
      ),
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_mic == _MicState.unavailable)
                const Text(
                  'Χειροκίνητος έλεγχος: η αναγνώριση Whisper εκτός σύνδεσης δεν είναι διαθέσιμη. Έλεγξε την άδεια μικροφώνου.',
                ),
              if (!widget.compact || _mic != _MicState.idle) ..._hints(),
            ],
          ),
        ),
      ),
    ],
  );
}
