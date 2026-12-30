import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

typedef _Frame = Map<String, dynamic>;

const _deadline = Duration(seconds: 8);

class _Phone {
  final wire = PhoneClient();
  final frames = StreamController<_Frame>.broadcast();
  Duration pongDelay = Duration.zero;
  final fifthPing = Completer<void>();
  int _pingCount = 0;
  Timer? _pongTimer;
  _Frame? _latest;

  Future<void> connect(LanController host, String name) async {
    addTearDown(() async {
      _pongTimer?.cancel();
      await wire.close();
      await frames.close();
    });
    await wire.connect(host.address, host.fingerprint, (message) {
      if (message['ping'] case final int ping) {
        if (++_pingCount == 5) fifthPing.complete();
        void pong() => wire.send({'type': 'pong', 'ping': ping});
        if (pongDelay == Duration.zero) {
          pong();
        } else {
          _pongTimer = Timer(pongDelay, pong);
        }
      } else {
        _latest = message;
        frames.add(message);
      }
    }, () {});
    wire.send({'type': 'join', 'name': name, 'heartbeat': true});
  }

  Future<_Frame> waitFor(bool Function(_Frame) matches) {
    final current = _latest;
    return current != null && matches(current)
        ? Future.value(current)
        : frames.stream.firstWhere(matches).timeout(_deadline);
  }

  void send(_Frame frame, String type, {int? buzzId}) {
    wire.send({
      'type': type,
      'session': frame['session'],
      'epoch': frame['epoch'],
      if (buzzId != null) ...{'id': buzzId, 'action': 'BUZZ'},
    });
  }
}

bool _canBuzz(_Frame frame) =>
    (frame['actions'] as List<dynamic>).contains('BUZZ');

Future<void> _afterCommand(
  LanController host,
  Peer peer,
  VoidCallback send,
) async {
  final lastPing = peer.lastPing;
  final processed = Completer<void>();
  void onUpdate() {
    // The next pong travels on the same connection after the command.
    if (!processed.isCompleted &&
        peer.lastPing > lastPing &&
        !peer.awaitingPong) {
      processed.complete();
    }
  }

  host.addListener(onUpdate);
  try {
    send();
    await processed.future.timeout(_deadline);
  } finally {
    host.removeListener(onUpdate);
  }
}

void main() {
  test('LAN buzz calibrates both phones and scores each epoch once', () async {
    final host = LanController();
    await host.start('127.0.0.1');
    addTearDown(() async {
      await host.stop();
      host.dispose();
    });

    final owner = Object();
    final winners = <int>[];
    final scores = [0, 0];
    var round = 1;
    void publish({bool open = true}) {
      host.publish(
        owner,
        LanFrame(
          child: const SizedBox(),
          game: 'Rapid Quiz',
          phase: open ? 'buzz' : 'answer',
          teams: const ['A', 'B'],
          scores: List.of(scores),
          active: 0,
          revision: round,
          buzz: open
              ? (team) {
                  winners.add(team);
                  scores[team]++;
                  publish(open: false);
                }
              : null,
        ),
      );
    }

    publish();
    final fast = _Phone();
    final slow = _Phone()..pongDelay = const Duration(milliseconds: 180);

    Future<String> assign(_Phone phone, String name, int team) async {
      final before = await phone.waitFor((frame) => frame['code'] != null);
      final id = host.peers.entries
          .singleWhere((e) => e.value.name == name)
          .key;
      host.assign(id, team);
      final assigned = await phone.waitFor(
        (frame) => frame['team'] == team && frame['epoch'] != before['epoch'],
      );
      phone.send(assigned, 'ready');
      return id;
    }

    await fast.connect(host, 'Fast');
    final fastId = await assign(fast, 'Fast', 0);
    await fast.waitFor(_canBuzz);
    await slow.connect(host, 'Slow');
    final slowId = await assign(slow, 'Slow', 1);
    final fastPeer = host.peers[fastId]!;
    final slowPeer = host.peers[slowId]!;
    final calibrating = await slow.waitFor(
      (frame) => frame['calibrating'] == true,
    );
    expect(calibrating['ready'], false);
    expect(calibrating['actions'], isEmpty);
    expect(calibrating['latencyMs'], isNull);
    expect(calibrating['unevenLatency'], false);
    expect(host.unevenLatency, false);

    await slow.fifthPing.future.timeout(_deadline);
    expect(slowPeer.latencyMs, isNull);
    expect(slowPeer.ready, false);
    expect(host.unevenLatency, false);

    final uneven = await Future.wait([
      fast.waitFor(
        (frame) => _canBuzz(frame) && frame['unevenLatency'] == true,
      ),
      slow.waitFor(
        (frame) => _canBuzz(frame) && frame['unevenLatency'] == true,
      ),
    ]);
    expect(host.unevenLatency, true);
    expect(uneven[0]['latencyMs'], isA<int>());
    expect(uneven[1]['latencyMs'], greaterThanOrEqualTo(150));

    slow.pongDelay = Duration.zero;
    final balanced = await Future.wait([
      fast.waitFor(
        (frame) => _canBuzz(frame) && frame['unevenLatency'] == false,
      ),
      slow.waitFor(
        (frame) => _canBuzz(frame) && frame['unevenLatency'] == false,
      ),
    ]);
    expect(host.unevenLatency, false);
    expect(balanced[0]['epoch'], balanced[1]['epoch']);

    // The first valid arrival can come from either socket.
    await Future.wait([
      _afterCommand(
        host,
        fastPeer,
        () => fast.send(balanced[0], 'act', buzzId: 1),
      ),
      _afterCommand(
        host,
        slowPeer,
        () => slow.send(balanced[1], 'act', buzzId: 1),
      ),
    ]);
    final winner = winners.single;
    expect(scores, winner == 0 ? [1, 0] : [0, 1]);
    final scored = await Future.wait([
      fast.waitFor((frame) => frame['phase'] == 'answer'),
      slow.waitFor((frame) => frame['phase'] == 'answer'),
    ]);
    for (final frame in scored) {
      expect(frame['scores'], scores);
      expect(frame['actions'], isEmpty);
    }

    round++;
    publish();
    final phones = [fast, slow];
    final peers = [fastPeer, slowPeer];
    final previous = await Future.wait(
      phones.map((phone) => phone.waitFor(_canBuzz)),
    );
    final delayedBuzz = Future<void>.delayed(const Duration(milliseconds: 150));
    round++;
    publish();
    final next = await Future.wait([
      for (var team = 0; team < phones.length; team++)
        phones[team].waitFor(
          (frame) =>
              _canBuzz(frame) && frame['epoch'] != previous[team]['epoch'],
        ),
    ]);
    await delayedBuzz;
    // A valid sequence with an expired epoch and a used sequence with a
    // fresh epoch must both be ignored.
    await _afterCommand(host, peers[winner], () {
      phones[winner].send(previous[winner], 'act', buzzId: 2);
      phones[winner].send(next[winner], 'act', buzzId: 1);
    });
    expect(winners, [winner]);

    host.holdForSave(true);
    await _afterCommand(
      host,
      fastPeer,
      () => fast.send(next[0], 'act', buzzId: 2),
    );
    expect(winners, [winner]);
    host.holdForSave(false);

    await assign(fast, 'Fast', 1);
    await fast.waitFor((frame) => frame['team'] == 1 && frame['ready'] == true);
    await assign(slow, 'Slow', 0);
    final swapped = await slow.waitFor(
      (frame) =>
          frame['team'] == 0 && frame['role'] == 'actor' && _canBuzz(frame),
    );
    await _afterCommand(
      host,
      fastPeer,
      () => fast.send(next[0], 'act', buzzId: 2),
    );
    expect(winners, [winner]);

    await _afterCommand(
      host,
      slowPeer,
      () => slow.send(swapped, 'act', buzzId: 2),
    );
    expect(winners, [winner, 0]);
    final finalScore = await fast.waitFor(
      (frame) =>
          frame['phase'] == 'answer' && frame['epoch'] != scored[0]['epoch'],
    );
    expect(finalScore['scores'], winner == 0 ? [2, 0] : [1, 1]);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
