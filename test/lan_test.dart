import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

void main() {
  test(
    'Only accepted actor gets a secret and an action is consumed once',
    () async {
      final host = LanController();
      await host.start('127.0.0.1');
      addTearDown(host.stop);
      var count = 0;
      final owner = Object();
      final frame = LanFrame(
        child: const SizedBox(),
        game: 'Wordplay',
        phase: 'playing',
        seconds: 30,
        judgeWords: const ['στόχος', 'λέξη'],
        teams: const ['Α', 'Β'],
        scores: const [0, 0],
        active: 0,
        player: 'Μαρία',
        secret: 'κρυφό',
        judgeSecret: 'κριτής',
        actions: {
          'Πάσο': () {
            count++;
          },
        },
      );
      host.publish(owner, frame);
      final client = PhoneClient();
      addTearDown(client.close);
      final frames = StreamController<Map<String, dynamic>>.broadcast();
      await client.connect(host.address, host.fingerprint, frames.add, () {});
      Future<Map<String, dynamic>> next(
        bool Function(Map<String, dynamic>) match,
      ) => frames.stream.firstWhere(match).timeout(const Duration(seconds: 5));
      client.send({'type': 'join', 'name': 'Μαρία'});
      final pending = await next((s) => s['code'] != null);
      expect(pending['secret'], isNull);
      final id = host.peers.keys.single;
      host.assign(id, 0, shared: true);
      client.send({'type': 'ready'});
      final hand = await next((s) => s['handoff'] == true);
      expect(hand['secret'], isNull);
      expect(hand['role'], 'actor');
      client.send({
        'type': 'accept',
        'session': hand['session'],
        'epoch': hand['epoch'],
      });
      final live = await next((s) => s['secret'] == 'κρυφό');
      expect(live.containsKey('judgeWords'), isFalse);
      final act = {
        'type': 'act',
        'session': live['session'],
        'epoch': live['epoch'],
        'id': 1,
        'action': 'Πάσο',
      };
      client.send({...act, 'epoch': -1});
      client.send({...act, 'action': 'Βαθμός'});
      client.send(act);
      client.send(act);
      await next((s) => s['epoch'] != live['epoch']);
      expect(count, 1);
      host.publish(owner, frame);
      final second = PhoneClient();
      addTearDown(second.close);
      final other = StreamController<Map<String, dynamic>>.broadcast();
      await second.connect(host.address, host.fingerprint, other.add, () {});
      second.send({'type': 'join', 'name': 'Β'});
      await other.stream.first;
      host.assign(host.peers.keys.last, 1, shared: true);
      second.send({'type': 'ready'});
      final request = await other.stream.firstWhere(
        (s) => s['handoff'] == true,
      );
      expect(request['role'], 'judge');
      expect(request['secret'], isNull);
      expect(request.containsKey('judgeWords'), isFalse);
      second.send({
        'type': 'accept',
        'session': request['session'],
        'epoch': request['epoch'],
      });
      final accepted = await other.stream.firstWhere(
        (s) => s['secret'] != null,
      );
      expect(accepted['secret'], 'κριτής');
      expect(accepted['judgeWords'], ['στόχος', 'λέξη']);
      Map<String, dynamic> requestMic(Map<String, dynamic> state, int token) =>
          {
            'type': 'mic',
            'session': state['session'],
            'epoch': state['epoch'],
            'nonce': token,
          };
      client.send(requestMic(accepted, 1));
      second.send(requestMic(accepted, 2));
      final grant = await other.stream.firstWhere((s) => s['micGrant'] == 2);
      expect(grant['epoch'], accepted['epoch']);
      expect(grant.containsKey('secret'), isFalse);
      expect(host.localJudgeAllowed, isFalse);
      expect((await next((s) => s['role'] == 'actor'))['secret'], 'κρυφό');
      host.kick(host.peers.keys.last);
      host.publish(owner, frame);
      host.assign(id, 1, shared: false);
      client.send({'type': 'ready'});
      final judge = await next((s) => s['team'] == 1 && s['ready'] == true);
      expect(judge['secret'], 'κριτής');
      expect(judge['actions'], isEmpty);
      client.send(requestMic(judge, 3));
      expect((await next((s) => s['team'] == 1))['micGrant'], isNull);
      host.clear(owner);
      expect((await next((s) => s['phase'] == 'Αναμονή'))['secret'], isNull);
    },
  );
}
