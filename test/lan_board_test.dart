import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:party_battle/lan/board.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/lan/wire.dart';

const _open = LanBoard(
  title: 'Από το ψηλότερο',
  top: 'Το ψηλότερο',
  bottom: 'Το χαμηλότερο',
  items: [LanItem('Αίτνα'), LanItem('Έβερεστ'), LanItem('Όλυμπος')],
);
const _solved = LanBoard(
  title: 'Από το ψηλότερο',
  top: 'Το ψηλότερο',
  bottom: 'Το χαμηλότερο',
  items: [
    LanItem('Έβερεστ', value: '8.849 μ.', right: true),
    LanItem('Αίτνα', value: '3.403 μ.', right: false),
  ],
);

void main() {
  test('a board survives the trip and drops everything unexpected', () {
    for (final board in [_open, _solved]) {
      final json = jsonDecode(jsonEncode(board.toJson()));
      expect(LanBoard.read(json)!.toJson(), board.toJson());
    }
    expect(jsonEncode(_open.toJson()), isNot(contains('value')));
    final sent = _open.toJson()..['solution'] = 'PRIVATE';
    (sent['items'] as List).first['answer'] = 'PRIVATE';
    expect(jsonEncode(LanBoard.read(sent)!.toJson()), isNot(contains('PRIV')));
    for (final bad in [
      null,
      'text',
      {'title': 1, 'top': '', 'bottom': '', 'items': []},
      {
        'title': '',
        'top': '',
        'bottom': '',
        'items': ['x'],
      },
    ]) {
      expect(LanBoard.read(bad), isNull);
    }
  });

  test('phones and TV get the options, and nothing while paused', () async {
    final host = LanController();
    await host.start('127.0.0.1');
    addTearDown(host.stop);
    await host.toggleTv();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final pair = await http.postUrl(Uri.parse('${host.tvUrl}/pair'));
    pair.headers.set('x-party-battle-tv', '1');
    final paired = await pair.close();
    final cookie = paired.cookies.single;
    await paired.drain<void>();
    host.approveTv(host.displays.keys.single);
    Future<Map> tv() async {
      final request = await http.getUrl(Uri.parse('${host.tvUrl}/state'));
      request.cookies.add(cookie);
      final response = await request.close();
      return jsonDecode(await response.transform(utf8.decoder).join()) as Map;
    }

    final client = PhoneClient();
    addTearDown(client.close);
    final messages = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(messages.close);
    await client.connect(host.address, host.fingerprint, messages.add, () {});
    final states = messages.stream.timeout(const Duration(seconds: 5));
    var next = states.firstWhere((s) => s['code'] != null);
    client.send({'type': 'join', 'name': 'Α1'});
    await next;
    final owner = Object();
    void publish(LanBoard board, {bool paused = false}) => host.publish(
      owner,
      LanFrame(
        game: 'Rank It',
        phase: 'answer',
        teams: const ['Α', 'Β'],
        scores: const [0, 0],
        active: 0,
        board: board,
        paused: paused,
        child: const SizedBox(),
      ),
    );
    publish(_open);
    next = states.firstWhere((s) => s['team'] == 1);
    host.assign(host.peers.keys.single, 1);
    final waiting = await next;
    expect(waiting['board'], isNull, reason: 'not ready yet');

    next = states.firstWhere((s) => s['board'] != null);
    client.send({
      'type': 'ready',
      'session': waiting['session'],
      'epoch': waiting['epoch'],
    });
    expect((await next)['board'], _open.toJson());
    expect((await tv())['board'], _open.toJson());

    next = states.firstWhere((s) => s['paused'] == true);
    publish(_open, paused: true);
    expect((await next)['board'], isNull);
    expect((await tv())['board'], isNull);

    next = states.firstWhere((s) => s['board'] != null);
    publish(_solved);
    expect((await next)['board'], _solved.toJson());
    expect((await tv())['board'], _solved.toJson());
  });
}
