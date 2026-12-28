@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

void main() {
  for (final (modern, shared) in [
    (true, true),
    (true, false),
    (false, false),
  ]) {
    test(
      'Private judge grants and TV isolation (v2=$modern shared=$shared)',
      () async {
        final host = LanController();
        await host.start('127.0.0.1');
        addTearDown(host.stop);
        final owner = Object();
        await host.toggleTv();
        final tv = HttpClient();
        addTearDown(() => tv.close(force: true));
        final req = await tv.postUrl(Uri.parse('${host.tvUrl}/pair'));
        req.headers.set('x-party-battle-tv', '1');
        final pair = await req.close();
        final cookie = pair.cookies.single;
        await pair.drain<void>();
        host.approveTv(host.displays.keys.single);
        Future<(PhoneClient, Stream<Map<String, dynamic>>)> connect(
          int team,
        ) async {
          final client = PhoneClient();
          final messages = StreamController<Map<String, dynamic>>.broadcast();
          addTearDown(client.close);
          await client.connect(
            host.address,
            host.fingerprint,
            messages.add,
            () {},
          );
          final states = messages.stream.timeout(const Duration(seconds: 4));
          client.send({
            'type': 'join',
            'name': 'P$team',
            if (modern) 'judgeVersion': 2,
          });
          await states.firstWhere((s) => s['code'] != null);
          host.assign(host.peers.keys.last, team, shared: shared && team == 1);
          client.send({'type': 'ready'});
          await states.firstWhere((s) => s['ready'] == true);
          return (client, states);
        }

        final (_, actor) = await connect(0);
        final (client, judge) = await connect(1);
        var index = 0;
        for (final (game, phase, allowed) in [
          ('Head Guess', 'live', true),
          ('Ten Seconds', 'live', true),
          ('Charades', 'live', true),
          ('Rapid Quiz', 'answer', true),
          ('Rapid Quiz', 'buzz', false),
          ('Head Guess', 'review', false),
          ('Rank It', 'answer', false),
          ('Popular Answer', 'live', false),
          ('Word Rush', 'live', false),
        ]) {
          final prompt = 'public ${++index}';
          final a = actor.firstWhere((s) => s['prompt'] == prompt);
          final j = judge.firstWhere((s) => s['prompt'] == prompt);
          final words = game == 'Charades' ? <String>[] : ['private example'];
          host.publish(
            owner,
            LanFrame(
              child: const SizedBox(),
              game: game,
              phase: phase,
              teams: const ['A', 'B'],
              scores: const [0, 0],
              active: 0,
              prompt: prompt,
              seconds: 9,
              judgeWords: words,
              judgeSecret: 'private rule',
            ),
          );
          final visible = await a;
          expect(visible.containsKey('judgeWords'), isFalse);
          expect(visible.toString(), isNot(contains('private')));
          var state = await j;
          if (state['handoff'] == true) {
            expect(state['secret'], isNull);
            expect(state.containsKey('judgeWords'), isFalse);
            final accepted = judge.firstWhere(
              (s) => s['prompt'] == prompt && s['handoff'] == false,
            );
            client.send({
              'type': 'accept',
              'session': state['session'],
              'epoch': state['epoch'],
            });
            state = await accepted;
          } else if (shared && allowed) {
            fail('New shared role needs handoff before receiving hints');
          }
          final screen = await tv.getUrl(Uri.parse('${host.tvUrl}/state'));
          screen.cookies.add(cookie);
          final response = await screen.close();
          expect(response.statusCode, 200);
          final data = await response.transform(utf8.decoder).join();
          expect(data, contains(game));
          expect(data, isNot(contains('private')));
          expect(data, isNot(contains('judgeWords')));
          expect(
            state['judgeWords'],
            modern && allowed ? words : null,
            reason: game,
          );
          if (modern && allowed) {
            final grant = judge.firstWhere((s) => s['micGrant'] == index);
            client.send({
              'type': 'mic',
              'session': state['session'],
              'epoch': state['epoch'],
              'nonce': index,
            });
            expect((await grant)['epoch'], state['epoch']);
            expect(host.hostJudgeAllowed, isFalse);
          }
        }
      },
    );
  }
}
