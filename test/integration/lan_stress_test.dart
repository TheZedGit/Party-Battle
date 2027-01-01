@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

typedef _State = Map<String, dynamic>;
const _seconds = int.fromEnvironment('LAN_SECONDS');
const _cycles = 20;
const _limit = Duration(seconds: 8);

// Distinct test labels let the receiver detect a card in the wrong field.
class _Card {
  const _Card(this.round);
  final int round;
  String get actor => 'ACTOR_ONLY_$round';
  String get judge => 'JUDGE_ONLY_$round';
  String get clue => 'WORDS_ONLY_$round';
}

class _Phone {
  _Phone(this.host, this.name, this.role);
  final LanController host;
  final String name, role;
  final wire = PhoneClient();
  final frames = StreamController<_State>.broadcast();
  late String id;
  int messages = 0;
  _State latest = {};

  Future<_State> until(bool Function(_State) matches) async {
    if (matches(latest)) return latest;
    return frames.stream
        .firstWhere(matches)
        .timeout(
          _limit,
          onTimeout: () {
            throw StateError(
              '$name timed out in ${latest['phase']}, role=${latest['role']}, ready=${latest['ready']}, handoff=${latest['handoff']}, paused=${latest['paused']}',
            );
          },
        );
  }

  Future<void> connect(int? team, {bool shared = true}) async {
    await wire.connect(host.address, host.fingerprint, (s) {
      if (s['ping'] case final int ping) {
        wire.send({'type': 'pong', 'ping': ping});
        return;
      }
      final hidden =
          s['paused'] == true ||
          s['handoff'] == true ||
          s['ready'] != true ||
          s['role'] == null;
      final data = jsonEncode(s);
      for (final marker in ['ACTOR_ONLY', 'JUDGE_ONLY', 'WORDS_ONLY']) {
        final authorized =
            !hidden &&
            s['role'] == role &&
            (marker == 'ACTOR_ONLY' ? role == 'actor' : role == 'judge');
        if (!authorized && data.contains(marker))
          fail('Private data in $name frame $messages');
      }
      if (hidden &&
          (s['secret'] != null ||
              s.containsKey('judgeWords') ||
              (s['actions'] as List).isNotEmpty))
        fail('Unmasked $name frame $messages');
      latest = s;
      messages++;
      frames.add(s);
    }, () {});
    wire.send({
      'type': 'join',
      'name': name,
      'heartbeat': _seconds > 0,
      'judgeVersion': 2,
    });
    await until((s) => s['code'] != null);
    expect(latest['ready'], false);
    id = host.peers.entries.singleWhere((e) => e.value.name == name).key;
    if (team == null) return;
    host.assign(id, team, shared: shared);
    final assigned = await until((s) => s['team'] == team);
    wire.send(command(assigned, 'ready'));
    await until((s) => s['ready'] == true);
  }

  _State command(_State s, String type) => {
    'type': type,
    'session': s['session'],
    'epoch': s['epoch'],
  };
  Future<void> accept() async {
    final hand = await until((s) => s['handoff'] == true && s['role'] == role);
    wire.send(command(hand, 'accept'));
    await until((s) => s['secret'] != null && s['role'] == role);
  }

  Future<void> close() async {
    await wire.close();
    await frames.close();
  }
}

class _Display {
  _Display(this.host);
  final LanController host;
  final client = HttpClient();
  Cookie? cookie;
  Future<String> get(String path, {int status = 200}) async {
    final request = await client.openUrl(
      path == '/pair' ? 'POST' : 'GET',
      Uri.parse('${host.tvUrl}$path'),
    );
    if (path == '/pair') request.headers.set('x-party-battle-tv', '1');
    if (cookie != null) request.cookies.add(cookie!);
    final response = await request.close().timeout(_limit);
    final text = await utf8.decoder.bind(response).join().timeout(_limit);
    expect(response.statusCode, status);
    if (path == '/pair') cookie = response.cookies.single;
    expect(text, isNot(matches(RegExp('ACTOR_ONLY|JUDGE_ONLY|WORDS_ONLY'))));
    return text;
  }

  Future<void> inspect(bool paused, int score) async {
    final s = jsonDecode(await get('/state')) as _State;
    expect(s['paused'], paused);
    expect(s['scores'], [score, 0]);
    expect(
      s.keys,
      unorderedEquals([
        'game',
        'phase',
        'round',
        'teams',
        'scores',
        'seconds',
        'active',
        'prompt',
        'board',
        'paused',
      ]),
    );
  }
}

void main() {
  test(
    'Hybrid reconnects, expired inputs and masked snapshots on real TLS and TV',
    () async {
      final host = LanController();
      await host.start('127.0.0.1');
      addTearDown(host.stop);
      await host.toggleTv();
      final display = _Display(host);
      addTearDown(() => display.client.close(force: true));
      await display.get('/pair');
      host.approveTv(host.displays.keys.single);
      final owner = Object();
      var pauses = 0, score = 0, closedMessages = 0;
      final clock = Stopwatch()..start();
      final deliveries = <int>[];
      void publish(int round, int seconds, {bool pause = false}) {
        final card = _Card(round);
        host.publish(
          owner,
          LanFrame(
            child: const SizedBox(),
            game: 'Wordplay',
            phase: 'playing',
            teams: const ['A', 'B'],
            scores: [score, 0],
            active: 0,
            player: 'Player',
            seconds: seconds,
            paused: pause,
            revision: round,
            secret: card.actor,
            judgeSecret: card.judge,
            judgeWords: [card.clue],
            actions: {'score': () => score++},
            onDisconnect: () => pauses++,
          ),
        );
      }

      final spectator = _Phone(host, 'Spectator', 'none');
      addTearDown(spectator.close);
      await spectator.connect(0, shared: false);
      final pending = _Phone(host, 'Pending', 'none');
      addTearDown(pending.close);
      await pending.connect(null);
      final judge = _Phone(host, 'Referee', 'judge');
      addTearDown(judge.close);
      await judge.connect(1);
      _State? replay;
      for (var round = 0; round < _cycles; round++) {
        final actor = _Phone(host, 'Player', 'actor');
        try {
          await actor.connect(0);
          if (round > 0) {
            expect(actor.latest['paused'], true);
            expect(actor.latest['secret'], isNull);
          }
          publish(round, 60);
          await actor.accept();
          await judge.until((s) => s['epoch'] == actor.latest['epoch']);
          await judge.accept();
          final ready = await actor.until(
            (s) => s['epoch'] == judge.latest['epoch'],
          );
          expect(ready['secret'], 'ACTOR_ONLY_$round');
          expect(judge.latest['judgeWords'], ['WORDS_ONLY_$round']);
          expect(judge.latest['secret'], 'JUDGE_ONLY_$round');
          await display.get('/');
          await display.inspect(false, score);
          final untilMs = (_seconds * 1000 * (round + 1)) ~/ _cycles;
          var tick = 0;
          do {
            final value = 59 - tick % 59;
            final sent = clock.elapsedMicroseconds;
            final actorReceived = actor
                .until((s) => s['seconds'] == value)
                .then((_) {
                  deliveries.add(clock.elapsedMicroseconds - sent);
                });
            final judgeReceived = judge
                .until((s) => s['seconds'] == value)
                .then((_) {
                  deliveries.add(clock.elapsedMicroseconds - sent);
                });
            publish(round, value);
            await Future.wait([actorReceived, judgeReceived]);
            tick++;
            if (_seconds > 0)
              await Future<void>.delayed(const Duration(seconds: 1));
          } while (clock.elapsedMilliseconds < untilMs);
          final action = {
            ...actor.command(ready, 'act'),
            'action': 'score',
            'id': 1,
          };
          if (replay != null) actor.wire.send(replay);
          actor.wire.send(action);
          actor.wire.send(action);
          await actor.until(
            (s) => s['epoch'] != ready['epoch'] && s['role'] == null,
          );
          expect(score, round + 1);
          expect(
            host.peers[actor.id]!.last,
            1,
            reason: 'Stale action must not win',
          );
          replay = {...action, 'id': 100};
          publish(round, 30);
          await actor.until(
            (s) => s['secret'] != null && s['scores'][0] == score,
          );
          await display.inspect(false, score);
          final public = await spectator.until(
            (s) =>
                s['scores'][0] == score &&
                s['seconds'] == 30 &&
                s['paused'] == false,
          );
          expect(public['role'], isNull);
          expect(public['game'], 'Wordplay');
          expect(pending.latest['game'], 'Party Battle');
        } finally {
          if (round.isOdd && actor.latest['ready'] == true) host.kick(actor.id);
          await actor.close();
          closedMessages += actor.messages;
        }
        await judge.until((s) => s['paused'] == true);
        await spectator.until((s) => s['paused'] == true);
        expect(pauses, round + 1);
        expect(host.peers.length, 3);
        await display.inspect(true, score);
        publish(round, 30, pause: true);
        await judge.until(
          (s) => s['paused'] == true && s['scores'][0] == score,
        );
      }
      final last = _Phone(host, 'Player', 'actor');
      addTearDown(last.close);
      await last.connect(0);
      expect(last.latest['paused'], true);
      publish(_cycles, 60);
      await last.accept();
      expect(last.latest['secret'], 'ACTOR_ONLY_$_cycles');
      expect(last.latest['scores'], [_cycles, 0]);
      host.clear(owner);
      await last.until(
        (s) => s['game'] == 'Party Battle' && s['ready'] == true,
      );
      expect(last.latest['secret'], isNull);

      closedMessages += last.messages;
      host.revokeTv(host.displays.keys.single);
      await display.get('/state', status: 401);
      expect(score, _cycles);
      expect(clock.elapsed.inSeconds, greaterThanOrEqualTo(_seconds));
      deliveries.sort();
      final p95 = deliveries[(deliveries.length * .95).ceil() - 1] / 1000;
      // ignore: avoid_print
      print(
        'LAN elapsed=${clock.elapsed.inSeconds}s drops=$pauses points=$score frames=${closedMessages + judge.messages + spectator.messages + pending.messages} deliveries=${deliveries.length} p95=${p95.toStringAsFixed(2)}ms',
      );
      if (_seconds >= 1800) expect(p95, lessThanOrEqualTo(150));
    },
    timeout: Timeout(Duration(seconds: _seconds + 150)),
  );
}
