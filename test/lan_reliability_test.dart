import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

class _Client {
  final wire = PhoneClient();
  final frames = StreamController<Map<String, dynamic>>.broadcast();
  bool answerHeartbeat = true;

  Future<void> connect(LanController host, String name) async {
    addTearDown(() async {
      await wire.close();
      await frames.close();
    });
    await wire.connect(host.address, host.fingerprint, (message) {
      if (message['ping'] case final int ping) {
        if (answerHeartbeat) wire.send({'type': 'pong', 'ping': ping});
      } else {
        frames.add(message);
      }
    }, () {});
    wire.send({'type': 'join', 'name': name, 'heartbeat': true});
  }

  Future<Map<String, dynamic>> next(
    bool Function(Map<String, dynamic>) check,
  ) => frames.stream.firstWhere(check).timeout(const Duration(seconds: 8));

  void send(Map<String, dynamic> state, String type, [String? action]) {
    wire.send({
      'type': type,
      'session': state['session'],
      'epoch': state['epoch'],
      if (action != null) ...{'id': 1, 'action': action},
    });
  }
}

void main() {
  test('Silent active peer pauses a covered host and must re-pair', () async {
    final host = LanController();
    await host.start('127.0.0.1');
    addTearDown(host.stop);
    var pauses = 0;
    var actions = 0;
    final owner = Object();
    final frame = LanFrame(
      child: const SizedBox(),
      game: 'Wordplay',
      phase: 'playing',
      teams: const ['A', 'B'],
      scores: const [0, 0],
      active: 0,
      player: 'Actor',
      secret: 'private',
      actions: {'pass': () => actions++},
      onDisconnect: () => pauses++,
    );
    host.publish(owner, frame);
    final actor = _Client();
    await actor.connect(host, 'Actor');
    await actor.next((s) => s['code'] != null);
    final approved = actor.next((s) => s['team'] == 0);
    host.assign(host.peers.keys.single, 0);
    final queued = actor.next((s) => s['calibrating'] == true);
    actor.send(await approved, 'ready');
    final waiting = await queued;
    expect(waiting['ready'], false);
    expect(waiting['actions'], []);
    expect(waiting['secret'], isNull);
    final active = await actor.next(
      (s) => s['secret'] == 'private' && s['latencyMs'] is int,
    );
    final spare = _Client();
    await spare.connect(host, 'Spectator');
    await spare.next((s) => s['code'] != null);
    final spectatorApproval = spare.next((s) => s['team'] == 1);
    host.assign(host.peers.keys.last, 1);
    spare.send(await spectatorApproval, 'ready');
    expect((await spare.next((s) => s['ready'] == true))['secret'], isNull);
    await spare.wire.close();
    await actor.next((s) => host.peers.length == 1);
    expect(pauses, 0);

    host.suspend(owner);
    expect((await actor.next((s) => s['paused'] == true))['secret'], isNull);
    actor.answerHeartbeat = false;
    await actor.next((s) => s['paused'] == true);
    for (var i = 0; i < 40 && host.peers.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 125));
    }
    expect(host.peers, isEmpty);
    expect(pauses, 1);

    final replacement = _Client();
    await replacement.connect(host, 'Actor');
    final pending = await replacement.next((s) => s['code'] != null);
    expect(pending['team'], isNull);
    expect(pending['secret'], isNull);
    final reassigned = replacement.next((s) => s['team'] == 0);
    host.assign(host.peers.keys.single, 0);
    final newApproval = await reassigned;
    replacement.send(active, 'ready');
    expect((await replacement.next((s) => s['team'] == 0))['ready'], false);
    replacement.send(newApproval, 'ready');
    expect(
      (await replacement.next((s) => s['ready'] == true))['secret'],
      isNull,
    );
    host.publish(owner, frame);
    expect((await replacement.next((s) => s['paused'] == true))['actions'], []);
    host.publish(
      owner,
      const LanFrame(
        child: SizedBox(),
        game: 'Wordplay',
        phase: 'playing',
        teams: ['A', 'B'],
        scores: [0, 0],
        active: 0,
        paused: true,
      ),
    );
    host.publish(owner, frame);
    await replacement.next((s) => s['secret'] == 'private');
    replacement.send(active, 'act', 'pass');
    await replacement.next((s) => s['secret'] == 'private');
    expect(actions, 0);
  });
}
