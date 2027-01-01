@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/bridge.dart';

void main() {
  test(
    'TV live stream and reconnect never reveal the answer, including during pause and revocation',
    () async {
      final host = LanController();
      await host.start('127.0.0.1');
      addTearDown(host.stop);
      await host.toggleTv();
      final owner = Object();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final pair = await client.postUrl(Uri.parse('${host.tvUrl}/pair'));
      pair.headers.set('x-party-battle-tv', '1');
      final response = await pair.close();
      final cookie = response.cookies.single;
      await response.drain<void>();
      final display = host.displays.keys.single;
      Future<HttpClientResponse> open() async {
        final request = await client.getUrl(Uri.parse('${host.tvUrl}/events'));
        request.cookies.add(cookie);
        return request.close().timeout(const Duration(seconds: 5));
      }

      final pending = await open();
      expect(pending.statusCode, 403);
      await pending.drain<void>();
      host.approveTv(display);
      const quiz = (
        player: 'private-player',
        prompt: 'private-actor',
        answer: 'private-solution',
        alias: 'private-alias',
      );
      void publish(int turn) {
        host.publish(
          owner,
          LanFrame(
            child: const SizedBox(),
            game: 'Rapid Quiz',
            phase: 'answer',
            teams: const ['Team A', 'Team B'],
            scores: [turn, 0],
            active: 0,
            seconds: 5,
            player: quiz.player,
            secret: quiz.prompt,
            judgeSecret: quiz.answer,
            judgeWords: [quiz.alias],
            prompt: 'Question $turn',
            actions: {'private-action': () {}},
            judgeActions: {'private-judge-action': () {}},
          ),
        );
      }

      Future<StreamIterator<String>> connect() async {
        final stream = await open();
        expect(stream.statusCode, 200);
        expect(stream.headers.contentType?.mimeType, 'text/event-stream');
        return StreamIterator(
          utf8.decoder
              .bind(stream)
              .transform(const LineSplitter())
              .where((line) => line.isNotEmpty),
        );
      }

      Future<void> read(
        StreamIterator<String> stream,
        int turn, {
        bool paused = false,
      }) async {
        while (await stream.moveNext()) {
          final line = stream.current;
          expect(line, startsWith('data: '));
          expect(line, isNot(contains('private-')));
          final data = jsonDecode(line.substring(6)) as Map;
          expect(
            data.keys,
            unorderedEquals([
              'game',
              'phase',
              'round',
              'scores',
              'teams',
              'active',
              'seconds',
              'paused',
              'prompt',
              'board',
            ]),
          );
          final n = data['scores'][0] as int;
          expect(data['prompt'], data['paused'] == true ? null : 'Question $n');
          if (n == turn && data['paused'] == paused) return;
        }
        fail('TV stream ended before turn $turn');
      }

      publish(0);
      final live = await connect();
      const limit = Duration(seconds: 5);
      await read(live, 0).timeout(limit);
      for (var i = 1; i <= 5; i++) {
        publish(i);
        await read(live, i).timeout(limit);
        host.suspend(owner);
        await read(live, i, paused: true).timeout(limit);
      }
      final replacement = await connect();
      await read(replacement, 5, paused: true).timeout(limit);
      publish(6);
      await Future.wait([read(live, 6), read(replacement, 6)]).timeout(limit);
      host.revokeTv(display);
      publish(7);
      for (final stream in [live, replacement]) {
        // A buffered heartbeat may still belong to the last approved state.
        while (await stream.moveNext().timeout(limit)) {
          expect(stream.current, isNot(contains('private-')));
          expect(stream.current, contains('Question 6'));
        }
        await stream.cancel();
      }
      final revoked = await open();
      expect(revoked.statusCode, 401);
      await revoked.drain<void>();
    },
  );
}
