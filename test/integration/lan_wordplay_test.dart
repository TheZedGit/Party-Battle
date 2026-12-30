@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';
import 'package:party_battle/main.dart';

import '../words_test.dart' show tap;

// Use actual loopback WebSockets with the normal pinned certificate check.
class _SocketBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

typedef _Frame = Map<String, dynamic>;

class _Endpoint {
  final client = PhoneClient();
  final frames = StreamController<_Frame>.broadcast();
  _Frame latest = {};
  final received = <_Frame>[];
  Future<_Frame> wait(bool Function(_Frame) check) async {
    if (check(latest)) return latest;
    return frames.stream.firstWhere(check).timeout(const Duration(seconds: 5));
  }

  Future<void> connect(String name, int team) async {
    await client.connect(lan.address, lan.fingerprint, (s) {
      latest = s;
      received.add(s);
      frames.add(s);
    }, () {});
    client.send({'type': 'join', 'name': name, 'judgeVersion': 2});
    await wait((s) => s['code'] != null);
    expect(latest['secret'], isNull);
    lan.assign(
      lan.peers.entries.singleWhere((e) => e.value.name == name).key,
      team,
    );
    await wait((s) => s['team'] == team);
    client.send({'type': 'ready'});
    await wait((s) => s['ready'] == true);
  }

  Future<void> close() async {
    await client.close();
    await frames.close();
  }
}

void main() {
  _SocketBinding();
  testWidgets('Wordplay from real TLS input through reconnect to final score', (
    t,
  ) async {
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final game = MatchGame(
      deck,
      deck.categories.take(3).toSet(),
      'Standard',
      first: 0,
    );
    final original = _Endpoint(),
        judge = _Endpoint(),
        bench = _Endpoint(),
        replacement = _Endpoint();
    final results = <List<int>>[];
    Future<void> network(Future<void> Function() task) async {
      await t.runAsync(task);
      expect(t.takeException(), isNull);
    }

    try {
      await network(() async {
        await lan.start('127.0.0.1');
        await original.connect('A1', 0);
        await judge.connect('B1', 1);
        await bench.connect('Bench', 0);
      });
      await t.pumpWidget(
        MaterialApp(
          home: TableGame(
            game: game,
            teams: const ['Alpha', 'Beta'],
            players: const [
              ['A1', 'A2'],
              ['B1', 'B2'],
            ],
            onExit: () {},
            onFinish: results.add,
          ),
        ),
      );
      await tap(t, 'Έτοιμος');
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      final first = game.current!;
      late _Frame old;
      await network(() async {
        old = await original.wait((s) => s['secret'] != null);
        expect(old['secret'], contains(first.target));
        expect(old.containsKey('judgeWords'), false);
        final ref = await judge.wait((s) => s['judgeWords'] != null);
        expect(ref['judgeWords'], [first.target, ...first.forbidden]);
        await bench.wait((s) => s['phase'] == 'playing');
        await original.client.close();
        await judge.wait((s) => s['paused'] == true);
      });
      await t.pump();
      expect(find.text('Σε παύση'), findsOneWidget);
      final remaining = game.remaining;
      await t.pump(const Duration(seconds: 8));
      expect(game.remaining, remaining);
      await network(() async {
        await replacement.connect('A1', 0);
        expect(replacement.latest['paused'], true);
        expect(replacement.latest['secret'], isNull);
      });
      await tap(t, 'Συνέχεια');
      await network(() async {
        final fresh = await replacement.wait((s) => s['secret'] != null);
        expect(fresh['secret'], old['secret']);
        expect(fresh['epoch'], isNot(old['epoch']));
        _Frame act(_Frame s, int seq) => {
          'type': 'act',
          'action': 'Σωστό',
          'session': s['session'],
          'epoch': s['epoch'],
          'id': seq,
        };
        replacement.client
          ..send({...act(old, 4), 'action': 'Πάσο'})
          ..send(act(fresh, 1))
          ..send(act(fresh, 1));
        await replacement.wait((s) => s['epoch'] != fresh['epoch']);
      });
      await t.pump();
      expect(game.entries, hasLength(1));
      expect(game.entries.single.outcome, Outcome.correct);
      expect(game.current!.id, isNot(first.id));
      final next = game.current!;
      await network(() async {
        final second = await replacement.wait(
          (s) => s['secret'] != null && s['secret'] != old['secret'],
        );
        expect(second['secret'], contains(next.target));
        await bench.wait((s) => s['epoch'] == second['epoch']);
        for (final state in bench.received) {
          expect(state['secret'], isNull);
          expect(state.containsKey('judgeWords'), false);
          expect(jsonEncode(state), isNot(contains(first.target)));
          expect(jsonEncode(state), isNot(contains(next.target)));
        }
      });
      await t.pump(const Duration(seconds: 60));
      await network(() async {
        final review = await judge.wait((s) => s['phase'] == 'review');
        expect(review['secret'], isNull);
        expect(review.containsKey('judgeWords'), false);
        judge.client.send({
          'type': 'act',
          'action': 'Κλείδωμα σκορ',
          'session': review['session'],
          'epoch': review['epoch'],
          'id': 1,
        });
        await judge.wait((s) => s['epoch'] != review['epoch']);
      });
      await t.pump();
      expect(game.scores, [2, 0]);
      for (var i = 1; i < 4; i++) {
        await tap(t, 'Έτοιμος');
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        await t.pump(const Duration(seconds: 60));
        await tap(t, 'Κλείδωμα σκορ');
      }
      expect(results, [
        [2, 0],
      ]);
      await network(() async {
        for (final endpoint in [replacement, judge, bench]) {
          final done = await endpoint.wait((s) => s['phase'] == 'result');
          expect(done['scores'], results.single);
          expect(done['secret'], isNull);
          expect(done['actions'], isEmpty);
        }
      });
    } finally {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await lan.stop();
        for (final phone in [original, judge, bench, replacement]) {
          await phone.close();
        }
      });
    }
  });
}
