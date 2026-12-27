import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'wire.dart';
import 'tv.dart';

final lan = LanController();

class LanFrame extends StatefulWidget {
  const LanFrame({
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
  final Map<String, VoidCallback> actions, judgeActions;
  final void Function(int)? buzz;
  final bool paused;
  final VoidCallback? onDisconnect;
  final Object? revision;
  @override
  State<LanFrame> createState() => _FrameState();
}

class _FrameState extends State<LanFrame> with WidgetsBindingObserver {
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lan.clear(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      lan.clear(this);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (current && foreground) {
        lan.publish(this, widget);
      } else {
        lan.clear(this);
      }
    });
    return widget.child;
  }
}

class Peer {
  Peer(this.name, this.code);
  final String name, code;
  int? team;
  bool ready = false, shared = false;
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
  // Keep the reservation through disconnect, stop and role changes. The
  // client counts 3s from sending the probe, the host 4s from receiving it.
  final _leaseAge = Stopwatch();
  Peer? _leaseOwner;
  bool get _reserved =>
      _leaseAge.isRunning && _leaseAge.elapsedMilliseconds < 4000;
  bool get localJudgeAllowed => !hosting && !_reserved;

  bool _eligible(Peer p) {
    final f = _frame;
    final role = _role(p);
    return f != null &&
        f.game == 'Wordplay' &&
        f.phase == 'playing' &&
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
    _session = base64Url.encode(List.generate(16, (_) => _random.nextInt(256)));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _send());
    notifyListeners();
  }

  Future<void> stop() async {
    _timer?.cancel();
    final server = _server, tv = _tv;
    _server = null;
    _tv = null;
    peers.clear();
    displays.clear();
    approvedDisplays.clear();
    _frame = null;
    _owner = null;
    _signature = null;
    _locked = false;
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
        other.accepted = null;
      }
    }
    p.team = team;
    p.shared = shared;
    p.ready = false;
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
    final critical =
        p.ready && (_actor(p) || _judge(p) || _frame?.buzz != null);
    peers.remove(id);
    if (critical) {
      _frame?.onDisconnect?.call();
      _locked = true;
    }
    _changed();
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
      frame.teams,
      frame.scores,
      frame.active,
      frame.judge,
      frame.player,
      frame.prompt,
      frame.secret,
      frame.judgeSecret,
      frame.judgeWords,
      frame.actions.keys.toList(),
      frame.judgeActions.keys.toList(),
      frame.buzz != null,
      frame.paused,
      frame.revision?.toString(),
    ]);
    if (_owner != owner || _signature != signature) {
      _epoch++;
    }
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
    if (!p.ready || _frame == null || _frame!.paused || _locked) return null;
    if (_actor(p))
      return 'actor:' + _frame!.game + ':' + (_frame!.player ?? '');
    if (_judge(p) &&
        (_frame!.judgeSecret != null || _frame!.judgeActions.isNotEmpty))
      return 'judge:' + _frame!.game + ':' + (_frame!.player ?? '');
    return null;
  }

  Map<String, VoidCallback> _actions(Peer p) {
    final f = _frame;
    if (f == null || !p.ready || f.paused || _locked) return {};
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
      );
      _changed();
      return;
    }
    if (p.team == null) return;
    if (msg['type'] == 'ready' && !p.ready) {
      p.ready = true;
      _changed();
      return;
    }
    if (!p.ready || msg['session'] != _session || msg['epoch'] != _epoch)
      return;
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

  void _send() {
    if (!hosting) return;
    final f = _frame;
    final public = <String, dynamic>{
      'game': f?.game ?? 'Party Battle',
      'phase': f?.phase ?? 'Αναμονή',
      'teams': f?.teams ?? ['Α', 'Β'],
      'scores': f?.scores ?? [0, 0],
      'seconds': f?.seconds,
      'active': f?.active,
      'prompt': f == null || f.paused ? null : f.prompt,
      'paused': f?.paused ?? false,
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
        'hybrid': hybrid,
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
