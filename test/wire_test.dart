@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/wire.dart';

void main() {
  test(
    'exchanges JSON over pinned TLS and reports both ends of a drop',
    () async {
      final server = PhoneServer();
      final client = PhoneClient();
      addTearDown(server.close);
      addTearDown(client.close);
      final request = Completer<(String, Map<String, dynamic>)>();
      final response = Completer<Map<String, dynamic>>();
      final serverLost = Completer<String>();
      final clientLost = Completer<void>();

      await server.start(
        '127.0.0.1',
        (peer, message) => request.complete((peer, message)),
        serverLost.complete,
      );
      expect(server.fingerprint, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(await client.probe(server.address), server.fingerprint);
      await client.connect(
        server.address,
        server.fingerprint,
        response.complete,
        clientLost.complete,
      );
      client.send({'command': 'join'});
      final (peer, message) = await request.future.timeout(
        const Duration(seconds: 5),
      );
      expect(message, {'command': 'join'});
      server.send(peer, {'status': 'pending'});
      expect(await response.future.timeout(const Duration(seconds: 5)), {
        'status': 'pending',
      });
      server.drop(peer);
      expect(await serverLost.future.timeout(const Duration(seconds: 5)), peer);
      await clientLost.future.timeout(const Duration(seconds: 5));
    },
  );

  test('refuses incorrect pins and refuses a public server address', () async {
    final server = PhoneServer();
    final client = PhoneClient();
    addTearDown(server.close);
    addTearDown(client.close);
    await expectLater(
      server.start('0.0.0.0', (_, _) {}, (_) {}),
      throwsArgumentError,
    );
    await server.start(
      '127.0.0.1',
      (_, _) => fail('A rejected connection must never deliver a message'),
      (_) {},
    );
    final replacement = server.fingerprint[0] == '0' ? '1' : '0';
    await expectLater(
      client.connect(
        server.address,
        replacement + server.fingerprint.substring(1),
        (_) {},
        () {},
      ),
      throwsA(isA<HandshakeException>()),
    );
  });

  test('rejects browser origins and oversized inbound messages', () async {
    final server = PhoneServer();
    addTearDown(server.close);
    final lost = Completer<String>();
    await server.start(
      '127.0.0.1',
      (_, _) => fail('Rejected input must not reach the application'),
      lost.complete,
    );
    final uri = Uri.parse('wss://${server.address}/play');
    final http = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..badCertificateCallback = (_, host, port) =>
          host == uri.host && port == uri.port;
    addTearDown(() => http.close(force: true));
    await expectLater(
      WebSocket.connect(
        uri.toString(),
        customClient: http,
        headers: {'Origin': 'http://127.0.0.1'},
      ),
      throwsA(isA<WebSocketException>()),
    );
    final socket = await WebSocket.connect(uri.toString(), customClient: http);
    addTearDown(socket.close);
    socket.listen((_) {});
    socket.add('{"data":"${'a' * (16 * 1024)}"}');
    expect(await lost.future.timeout(const Duration(seconds: 5)), isNotEmpty);
  });
}
