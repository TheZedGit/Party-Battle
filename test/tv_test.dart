@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/lan/tv.dart';

void main() {
  test('TV sends the latest snapshot queued during a flush', () async {
    final tv = TvServer();
    final client = HttpClient();
    addTearDown(tv.close);
    addTearDown(() => client.close(force: true));
    await tv.start('127.0.0.1', (id, _) => tv.approve(id));

    final pair = await client.postUrl(Uri.parse('${tv.url}/pair'));
    pair.headers.set('x-party-battle-tv', '1');
    final pairing = await pair.close();
    final cookie = pairing.cookies.single;
    await pairing.drain<void>();
    final request = await client.getUrl(Uri.parse('${tv.url}/events'));
    request.cookies.add(cookie);
    final events = await request.close();
    final snapshots = StreamIterator(
      events
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .where((line) => line.startsWith('data: ')),
    );
    addTearDown(snapshots.cancel);
    expect(await snapshots.moveNext(), isTrue);

    // Both updates after the first publish occur in the same event-loop turn,
    // while the first write still owns the response sink.
    tv.publish({'phase': 'first'});
    tv.publish({'phase': 'superseded'});
    tv.publish({'phase': 'latest', 'paused': true});

    Future<void> readLatest() async {
      while (await snapshots.moveNext()) {
        final snapshot = jsonDecode(snapshots.current.substring(6));
        expect(snapshot['phase'], isNot('superseded'));
        if (snapshot['phase'] == 'latest') {
          expect(snapshot['paused'], isTrue);
          return;
        }
      }
      fail('TV stream ended before the latest snapshot');
    }

    // The queued state must arrive without waiting for the heartbeat.
    await readLatest().timeout(const Duration(milliseconds: 500));
  });

  test(
    'TV requires approval, projects public state and revokes access',
    () async {
      final tv = TvServer();
      final client = HttpClient();
      addTearDown(tv.close);
      addTearDown(() => client.close(force: true));
      final approvals = <String, String>{};
      await tv.start('127.0.0.1', (id, code) => approvals[id] = code);

      Future<HttpClientResponse> request(
        String path, {
        String method = 'GET',
        Cookie? cookie,
        String? origin,
      }) async {
        final request = await client.openUrl(
          method,
          Uri.parse('${tv.url}$path'),
        );
        if (path == '/pair') request.headers.set('x-party-battle-tv', '1');
        if (cookie != null) request.cookies.add(cookie);
        if (origin != null) request.headers.set('origin', origin);
        return request.close();
      }

      final page = await request('/');
      expect(
        await page.transform(utf8.decoder).join(),
        contains('Party Battle'),
      );

      final anonymous = await request('/state');
      expect(anonymous.statusCode, HttpStatus.unauthorized);
      await anonymous.drain<void>();
      final foreign = await request(
        '/pair',
        method: 'POST',
        origin: 'https://other.invalid',
      );
      expect(foreign.statusCode, HttpStatus.forbidden);
      await foreign.drain<void>();
      expect(approvals, isEmpty);

      final pair = await request('/pair', method: 'POST');
      expect(pair.statusCode, HttpStatus.ok);
      final cookie = pair.cookies.single;
      expect(cookie.httpOnly, isTrue);
      final pairing = jsonDecode(await pair.transform(utf8.decoder).join());
      expect(pairing['code'], approvals.values.single);
      expect(pairing['code'], matches(r'^\d{6}$'));
      final pending = await request('/state', cookie: cookie);
      expect(pending.statusCode, HttpStatus.forbidden);
      await pending.drain<void>();
      tv.approve(approvals.keys.single);

      tv.publish({
        'game': 'Wordplay',
        'phase': 'playing',
        'round': '2 / 4',
        'teams': [
          'Κορυφές',
          {'answer': 'PRIVATE'},
          'Κύματα',
        ],
        'scores': [
          12,
          10,
          {'answer': 'PRIVATE'},
        ],
        'seconds': 42,
        'active': 0,
        'prompt': {'answer': 'PRIVATE'},
        'board': {
          'title': 'Σειρά',
          'top': 'Πρώτο',
          'bottom': 'Τελευταίο',
          'solution': ['PRIVATE'],
          'items': [
            {'label': 'Έβερεστ', 'answer': 'PRIVATE'},
          ],
        },
        'paused': false,
        'answers': ['PRIVATE'],
      });
      final state = await request('/state', cookie: cookie);
      expect(state.statusCode, HttpStatus.ok);
      final payload = await state.transform(utf8.decoder).join();
      expect(payload, isNot(contains('PRIVATE')));
      expect(jsonDecode(payload), {
        'game': 'Wordplay',
        'phase': 'Σε εξέλιξη',
        'round': '2 / 4',
        'teams': ['Κορυφές', 'Κύματα'],
        'scores': [12, 10],
        'seconds': 42,
        'active': 0,
        'prompt': null,
        'board': {
          'title': 'Σειρά',
          'top': 'Πρώτο',
          'bottom': 'Τελευταίο',
          'items': [
            {'label': 'Έβερεστ'},
          ],
        },
        'paused': false,
      });

      final events = await request('/events', cookie: cookie);
      expect(events.headers.contentType?.mimeType, 'text/event-stream');
      final received = StreamIterator(
        events.transform(utf8.decoder).transform(const LineSplitter()),
      );
      addTearDown(received.cancel);
      expect(await received.moveNext(), isTrue);
      expect(received.current, 'data: $payload');

      final action = await request('/action', method: 'POST', cookie: cookie);
      expect(action.statusCode, HttpStatus.notFound);
      await action.drain<void>();
      tv.publish({'phase': 'flushing'});
      tv.publish({'phase': 'queued'});
      tv.revoke(approvals.keys.single);
      tv.publish({'phase': 'revoked'});
      Future<void> readUntilClosed() async {
        while (await received.moveNext()) {
          expect(received.current, isNot(contains('"phase":"queued"')));
          expect(received.current, isNot(contains('"phase":"revoked"')));
        }
      }

      await readUntilClosed().timeout(const Duration(seconds: 2));
      final revoked = await request('/state', cookie: cookie);
      expect(revoked.statusCode, HttpStatus.unauthorized);
      await revoked.drain<void>();
    },
  );
}
