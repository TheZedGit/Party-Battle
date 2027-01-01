import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/widgets.dart';
import '../awake.dart';
import '../round_ui.dart';
import 'board.dart';
import 'wire.dart';
import 'tv.dart';

const lanSignalTimeout = Duration(seconds: 3);

final lan = LanController();

class LanFrame extends StatefulWidget {
  const LanFrame({
    this.round,
    super.key,
    required this.child,
    required this.game,
    required this.phase,
    required this.teams,
    required this.scores,
    this.seconds,
    this.active,
    this.judge,
    this.player,
    this.prompt,
    this.board,
    this.secret,
    this.judgeSecret,
    this.judgeWords,
    this.actions = const {},
    this.judgeActions = const {},
    this.buzz,
    this.paused = false,
    this.onDisconnect,
    this.revision,
  });
  final Widget child;
  final String game, phase;
  final List<String> teams;
  final List<int> scores;
  final int? seconds, active, judge;
  final String? player, prompt, secret, judgeSecret;
  final List<String>? judgeWords;

  /// Public like [prompt].
  final LanBoard? board;
  final Map<String, VoidCallback> actions, judgeActions;
  final void Function(int)? buzz;
  final bool paused;
  final VoidCallback? onDisconnect;
  final Object? revision;
  final String? round;
  @override
  State<LanFrame> createState() => _FrameState();
}

class _FrameState extends State<LanFrame> with WidgetsBindingObserver {
  static const _idlePhases = {
    'games',
    'content',
    'roster',
    'finalScore',
    'result',
    'done',
  };
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    keepAwake(this, false);
    lan.clear(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      keepAwake(this, false);
      lan.suspend(this, pause: true);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      keepAwake(
        this,
        foreground && !widget.paused && !_idlePhases.contains(widget.phase),
      );
      if (current && foreground) {
        lan.publish(this, widget);
      } else {
        lan.suspend(this);
      }
    });
    return LateTapGuard(
      phase: widget.phase,
      seconds: widget.seconds,
      child: widget.child,
    );
  }
}

class Peer {
  Peer(
    this.name,
    this.code,
    this.heartbeat,
    this.lastSeen, {
    this.judgeV2 = false,
  });
  final bool judgeV2;
  final String name, code;
  final bool heartbeat;
  int lastSeen, lastPing = 0, ping = 0;
  bool awaitingPong = false;
  final _samples = <int>[];

  int? get latencyMs {
    if (_samples.length < 5) return null;
    final sorted = [..._samples]..sort();
    return sorted[2];
  }

  int? team;
  bool ready = false, shared = false, waitingForLatency = false;
  int last = 0;
  String? accepted;
}

class LanController extends ChangeNotifier {
  final peers = <String, Peer>{};
  final displays = <String, String>{};
  final approvedDisplays = <String>{};
  final _random = Random.secure();
  PhoneServer? _server;
  TvServer? _tv;
  Timer? _timer;
  final _clock = Stopwatch();
  int _ticks = 0;
  String _ip = '', _session = '';
  bool hybrid = true;
  bool get hosting => _server != null;
  String get address => _server?.address ?? '';
  String get fingerprint => _server?.fingerprint ?? '';
  String get tvUrl => _tv?.url ?? '';
  int _epoch = 0;
  String? _signature;
  Object? _owner;
  LanFrame? _frame;
  bool _locked = false;
  bool _saving = false;
  void holdForSave(bool value) {
    if (_saving == value) return;
    _saving = value;
    if (!value) _send();
  }

  bool _suspended = false, _pausePending = false;

  bool get unevenLatency {
    final samples = [
      for (final team in [0, 1]) _first(team)?.latencyMs,
    ];
    final [first, second] = samples;
    return first != null && second != null && (first - second).abs() >= 80;
  }

  // Keep the reservation through disconnect, stop and role changes. The
  // client counts 3s from sending the probe, the host 4s from receiving it.
  final _leaseAge = Stopwatch();
  Peer? _leaseOwner;
  bool get _reserved =>
      _leaseAge.isRunning && _leaseAge.elapsedMilliseconds < 4000;
  bool get localJudgeAllowed => !hosting && !_reserved;
  // Host-only modes keep concealed answers and ephemeral word history local.
  // Wait for any previous remote grant to expire, including on disconnect.
  bool get hostJudgeAllowed => !_reserved;

  bool _eligible(Peer p) {
    final f = _frame;
    final role = _role(p);
    if (f == null) return false;
    final supported = switch ((f.game, f.phase)) {
      ('Wordplay', 'playing') => true,
      ('Head Guess' || 'Ten Seconds' || 'Charades', 'live') ||
      ('Rapid Quiz', 'answer') => p.judgeV2,
      _ => false,
    };
    return supported &&
        (f.seconds ?? 0) > 0 &&
        f.judgeWords != null &&
        f.judgeSecret != null &&
        role != null &&
        role.startsWith('judge:') &&
        p.accepted == role;
  }

  Future<void> start(String ip) async {
    if (hosting) return;
    final server = PhoneServer();
    await server.start(ip, _receive, _lost);
    _ip = ip;
    _server = server;
    keepAwake(this, true);
    _session = base64Url.encode(List.generate(16, (_) => _random.nextInt(256)));
    _clock
      ..reset()
      ..start();
    _ticks = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    notifyListeners();
  }

  Future<void> stop() async {
    _timer?.cancel();
    _clock.stop();
    final server = _server, tv = _tv;
    _server = null;
    keepAwake(this, false);
    _tv = null;
    peers.clear();
    displays.clear();
    approvedDisplays.clear();
    _frame = null;
    _owner = null;
    _signature = null;
    _locked = false;
    _suspended = false;
    _pausePending = false;
    notifyListeners();
    await Future.wait([
      if (server != null) server.close(),
      if (tv != null) tv.close(),
    ]);
  }

  Future<void> toggleTv() async {
    final old = _tv;
    if (old != null) {
      _tv = null;
      displays.clear();
      approvedDisplays.clear();
      await old.close();
    } else if (hosting) {
      final server = TvServer();
      final session = _session;
      await server.start(_ip, (id, code) {
        if (_tv != server) return;
        displays[id] = code;
        notifyListeners();
      });
      if (!hosting || session != _session || _tv != null) {
        await server.close();
        return;
      }
      _tv = server;
      _send();
    }
    notifyListeners();
  }

  void approveTv(String id) {
    if (!displays.containsKey(id)) return;
    _tv?.approve(id);
    approvedDisplays.add(id);
    notifyListeners();
  }

  void revokeTv(String id) {
    _tv?.revoke(id);
    approvedDisplays.remove(id);
    displays.remove(id);
    notifyListeners();
  }

  void setHybrid(bool value) {
    if (hybrid == value) return;
    hybrid = value;
    for (final p in peers.values) {
      p.team = null;
      p.ready = false;
      p.waitingForLatency = false;
      p.accepted = null;
      p.shared = false;
    }
    _changed();
  }

  void assign(String id, int team, {bool shared = false}) {
    final p = peers[id];
    if (p == null || team < 0 || team > 1) return;
    shared = hybrid && shared;
    for (final other in peers.values) {
      if (other.team == team &&
          ((shared && other.shared) ||
              other.name.toLowerCase() == p.name.toLowerCase())) {
        other.team = null;
        other.ready = false;
        other.waitingForLatency = false;
        other.accepted = null;
      }
    }
    p.team = team;
    p.shared = shared;
    p.ready = false;
    p.waitingForLatency = false;
    p.accepted = null;
    _changed();
  }

  void kick(String id) {
    _lost(id);
    _server?.drop(id);
  }

  void _lost(String id) {
    final p = peers[id];
    if (p == null) return;
    final f = _frame;
    final critical =
        f != null &&
        !f.paused &&
        p.ready &&
        (_actor(p) ||
            (_judge(p) &&
                (f.judgeSecret != null || f.judgeActions.isNotEmpty)) ||
            (f.buzz != null && p == _first(p.team)));
    peers.remove(id);
    if (critical) _pauseHost();
    _changed();
  }

  void _pauseHost() {
    final pause = _frame?.onDisconnect;
    if (_pausePending || pause == null || _frame!.paused) return;
    _pausePending = true;
    pause();
  }

  void suspend(Object owner, {bool pause = false}) {
    if (_owner != owner) return;
    if (pause) _pauseHost();
    if (_suspended) return;
    _suspended = true;
    _changed();
  }

  void _tick() {
    final now = _clock.elapsedMilliseconds;
    for (final entry in peers.entries.toList()) {
      final p = entry.value;
      if (!p.heartbeat) continue;
      if (now - p.lastSeen >= lanSignalTimeout.inMilliseconds) {
        _server?.drop(entry.key);
      } else if (!p.awaitingPong &&
          now - p.lastPing >= (p.latencyMs == null ? 250 : 1000)) {
        p.lastPing = now;
        p.awaitingPong = true;
        p.ping = _random.nextInt(1 << 31);
        _server?.send(entry.key, {'ping': p.ping});
      }
    }
    if (++_ticks % 4 == 0) _send();
  }

  void _changed() {
    _epoch++;
    _send();
    notifyListeners();
  }

  void publish(Object owner, LanFrame frame) {
    if (!hosting) return;
    final signature = jsonEncode([
      frame.game,
      frame.phase,
      frame.round,
      frame.teams,
      frame.scores,
      frame.active,
      frame.judge,
      frame.player,
      frame.prompt,
      frame.board?.toJson(),
      frame.secret,
      frame.judgeSecret,
      frame.judgeWords,
      frame.actions.keys.toList(),
      frame.judgeActions.keys.toList(),
      frame.buzz != null,
      frame.paused,
      frame.revision?.toString(),
    ]);
    if (_owner != owner || _signature != signature || _suspended) {
      _epoch++;
    }
    if (_owner != owner || frame.paused) _pausePending = false;
    _suspended = false;
    _signature = signature;
    _frame = frame;
    _owner = owner;
    _locked = false;
    _send();
  }

  void clear(Object owner) {
    if (_owner != owner) return;
    _frame = null;
    _owner = null;
    _signature = null;
    _epoch++;
    _locked = false;
    _suspended = false;
    _pausePending = false;
    for (final p in peers.values) {
      p.accepted = null;
    }
    _send();
  }

  Peer? _first(int? team, [String? name]) {
    if (team == null) return null;
    final list = peers.values.where((p) => p.ready && p.team == team);
    if (name != null && name.isNotEmpty) {
      return list
              .where(
                (p) =>
                    !p.shared &&
                    p.name.toLowerCase() == name.trim().toLowerCase(),
              )
              .firstOrNull ??
          list.where((p) => p.shared).firstOrNull;
    }
    return list.firstOrNull;
  }

  bool _actor(Peer p) => p == _first(_frame?.active, _frame?.player);
  bool _judge(Peer p) {
    final active = _frame?.active;
    return p == _first(_frame?.judge ?? (active == null ? null : 1 - active));
  }

  String? _role(Peer p) {
    if (!p.ready || _frame == null || _masked || _locked) return null;
    if (_actor(p))
      return 'actor:' + _frame!.game + ':' + (_frame!.player ?? '');
    if (_judge(p) &&
        (_frame!.judgeSecret != null || _frame!.judgeActions.isNotEmpty))
      return 'judge:' + _frame!.game + ':' + (_frame!.player ?? '');
    return null;
  }

  Map<String, VoidCallback> _actions(Peer p) {
    final f = _frame;
    if (f == null || !p.ready || _masked || _locked) return {};
    final role = _role(p);
    return {
      if (role != null && p.accepted == role)
        ...(_actor(p) ? f.actions : f.judgeActions),
      if (f.buzz != null && p == _first(p.team)) 'BUZZ': () => f.buzz!(p.team!),
    };
  }

  void _receive(String id, Map<String, dynamic> msg) {
    if (!hosting) return;
    final p = peers[id];
    if (p == null) {
      final name = msg['name'];
      if (msg['type'] != 'join' ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 40 ||
          RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]').hasMatch(name)) {
        _server?.drop(id);
        return;
      }
      peers[id] = Peer(
        name.trim(),
        _random.nextInt(1000000).toString().padLeft(6, '0'),
        msg['heartbeat'] == true,
        _clock.elapsedMilliseconds,
        judgeV2: msg['judgeVersion'] == 2,
      );
      _changed();
      return;
    }
    if (p.heartbeat &&
        _clock.elapsedMilliseconds - p.lastSeen >=
            lanSignalTimeout.inMilliseconds) {
      _server?.drop(id);
      return;
    }
    if (msg['type'] == 'pong') {
      if (!p.heartbeat || !p.awaitingPong || msg['ping'] != p.ping) return;
      p.awaitingPong = false;
      p.lastSeen = _clock.elapsedMilliseconds;
      if (p._samples.length == 5) p._samples.removeAt(0);
      p._samples.add(p.lastSeen - p.lastPing);
      if (p.waitingForLatency && p.latencyMs != null) {
        p.waitingForLatency = false;
        p.ready = true;
        _changed();
      } else {
        notifyListeners();
      }
      return;
    }
    if (p.team == null || _saving) return;
    final current = msg['session'] == _session && msg['epoch'] == _epoch;
    if (msg['type'] == 'ready' && !p.ready && (!p.heartbeat || current)) {
      if (p.heartbeat && p.latencyMs == null) {
        p.waitingForLatency = true;
      } else {
        p.ready = true;
      }
      _changed();
      return;
    }
    if (!p.ready || !current) return;
    if (msg['type'] == 'mic') {
      final nonce = msg['nonce'];
      if (nonce is! int || !_eligible(p) || (_reserved && _leaseOwner != p))
        return;
      _leaseOwner = p;
      _leaseAge
        ..reset()
        ..start();
      _server?.send(id, {
        'micGrant': nonce,
        'session': _session,
        'epoch': _epoch,
      });
      return;
    }
    if (msg['type'] == 'accept' && p.shared && _role(p) != null) {
      p.accepted = _role(p);
      _changed();
      return;
    }
    final seq = msg['id'];
    if (msg['type'] != 'act' || seq is! int || seq <= p.last) return;
    final action = _actions(p)[msg['action']];
    if (action == null) return;
    p.last = seq;
    _epoch++;
    _locked = true;
    action();
    _send();
  }

  bool get _masked => _suspended || _pausePending || (_frame?.paused ?? false);

  void _send() {
    if (!hosting || (_saving && !_masked)) return;
    final f = _frame;
    final public = <String, dynamic>{
      'game': f?.game ?? 'Party Battle',
      'phase': f?.phase ?? 'Αναμονή',
      'round': f?.round,
      'teams': f?.teams ?? ['Α', 'Β'],
      'scores': f?.scores ?? [0, 0],
      'seconds': f?.seconds,
      'active': f?.active,
      'prompt': _masked ? null : f?.prompt,
      'board': _masked ? null : f?.board?.toJson(),
      'paused': _masked,
    };
    _tv?.publish(public);
    for (final entry in peers.entries.toList()) {
      final p = entry.value;
      final role = _role(p);
      if (!p.shared || (!_locked && role == null)) {
        p.accepted = role;
      }
      final handoff = role != null && p.accepted != role;
      _server?.send(entry.key, {
        if (p.ready)
          ...public
        else ...{
          'game': 'Party Battle',
          'phase': 'Αναμονή',
          'teams': ['Α', 'Β'],
          'scores': [0, 0],
          'paused': false,
        },
        'session': _session,
        'epoch': _epoch,
        'code': p.code,
        'team': p.team,
        'ready': p.ready,
        'calibrating': p.waitingForLatency,
        'hybrid': hybrid,
        'latencyMs': p.latencyMs,
        'unevenLatency': p.ready && f?.buzz != null && unevenLatency,
        'handoff': handoff,
        if (_eligible(p)) 'judgeWords': f!.judgeWords,
        'role': role == null
            ? null
            : _actor(p)
            ? 'actor'
            : 'judge',
        'player': p.ready ? f?.player : null,
        'secret': role == null || handoff
            ? null
            : _actor(p)
            ? f!.secret
            : f!.judgeSecret,
        'actions': _actions(p).keys.toList(),
      });
    }
  }
}
