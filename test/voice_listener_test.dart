import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:party_battle/voice/listener.dart';

void main() {
  const channel = MethodChannel('party_battle/judge');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late VoiceListener listener;

  void mockNative([Future<bool> Function(MethodCall)? intercept]) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return intercept == null ? true : await intercept(call);
    });
  }

  setUp(() {
    calls.clear();
    listener = VoiceListener();
    mockNative();
  });

  tearDown(() async {
    await listener.stop();
    listener.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> event(
    String method,
    String id, [
    String? text,
    Object? alternatives,
  ]) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, {
          'id': id,
          if (text != null) 'text': text,
          if (alternatives != null) 'alternatives': alternatives,
        }),
      ),
      null,
    );
  }

  String idFor(MethodCall call) => call.arguments['id'] as String;

  test('tracks speech and matches an inflected Greek term once', () async {
    var hits = 0;
    var endings = 0;
    expect(
      await listener.start(
        'γάτα',
        () => hits++,
        () => endings++,
        expected: 'γάτας',
      ),
      true,
    );
    final start = calls.single;
    expect(start.method, 'start');
    expect(start.arguments, {
      'id': idFor(start),
      'ms': 10000,
      'wordplay': true,
    });
    expect(listener.hasSpeech, false);

    await event('text', idFor(start), '…');
    expect(listener.hasSpeech, false);
    await event('text', idFor(start), 'αγάτα');
    expect(listener.hasSpeech, true);
    expect(hits, 0);
    expect(listener.hasExpectedSpeech, false);
    await event('text', idFor(start), 'η γάτα');
    expect(listener.hasExpectedSpeech, false);
    await event('text', idFor(start), 'της ΓΆΤΑΣ');
    expect(listener.hasExpectedSpeech, true);
    await event('text', idFor(start), 'της γάτας και η γάτα');
    expect(hits, 1);
    await event('text', idFor(start), 'άλλη λέξη');
    await event('ended', idFor(start));
    await event('ended', idFor(start));
    expect(endings, 1);
    expect(listener.hasExpectedSpeech, true);
    expect(listener.hasSpeech, true);
    expect(calls, hasLength(1));
  });

  test(
    'valid final alternatives only update the recovery diagnostic',
    () async {
      var hits = 0;
      await listener.start(
        'ποδήλατο',
        () => hits++,
        () {},
        expected: 'ποδήλατα',
      );
      final previous = idFor(calls.single);
      await listener.stop();
      await listener.start(
        'ποδήλατο',
        () => hits++,
        () {},
        expected: 'ποδήλατα',
      );
      final current = idFor(calls.last);
      await event('text', previous, 'άλλη φράση', [
        'τα ποδήλατα',
        'με ποδήλατα',
      ]);
      expect(listener.hasSpeech, false);
      expect(listener.hasExpectedSpeech, false);

      await event('text', current, 'άλλη φράση', ['με ποδήλατα']);
      expect(listener.hasExpectedSpeech, false);
      await event('text', current, 'άλλη φράση', [
        'τα ποδήλατα',
        'με ποδήλατα',
      ]);
      expect(listener.hasExpectedSpeech, false);
      expect(listener.detectedFromAlternatives, false);
      expect(hits, 0);

      const exact = ['ένα ποδήλατο', 'με ποδήλατο'];
      await event('text', current, 'άλλη φράση', exact);
      await event('text', current, 'άλλη φράση', exact);
      expect(hits, 1);
      expect(listener.detectedFromAlternatives, true);
      await event('text', current, 'τα ποδήλατα');
      expect(listener.hasExpectedSpeech, true);
      expect(listener.detectedFromAlternatives, false);
      expect(hits, 1);
    },
  );

  test('stop ignores late events and the next start resets speech', () async {
    var hits = 0;
    var endings = 0;
    expect(
      await listener.start(
        'γάτα',
        () => hits++,
        () => endings++,
        expected: 'γάτα',
      ),
      true,
    );
    final previous = idFor(calls.single);
    await event('text', previous, 'γάτα');
    expect(listener.hasExpectedSpeech, true);
    await listener.stop();
    expect(listener.hasSpeech, true);
    expect(calls.last.method, 'stop');
    expect(idFor(calls.last), previous);

    expect(
      await listener.start(
        'γάτα',
        () => hits++,
        () => endings++,
        expected: 'γάτα',
      ),
      true,
    );
    final current = idFor(calls.last);
    expect(current, isNot(previous));
    await event('text', previous, 'γάτα');
    await event('ended', previous);
    expect(listener.hasSpeech, false);
    expect(hits, 1);
    expect(endings, 0);
    expect(listener.hasExpectedSpeech, false);
    await event('text', current, 'γάτα');
    expect(hits, 2);
    expect(listener.hasExpectedSpeech, true);
  });

  test(
    'disposing invalidates callbacks during a pending native start',
    () async {
      final reply = Completer<bool>();
      mockNative((call) async => call.method == 'start' ? reply.future : true);
      final started = listener.start('γάτα', () => fail('late hit'), () {
        fail('stop surfaced as a native end');
      });
      final previous = idFor(calls.single);
      listener.dispose();
      expect(calls.map((call) => call.method), ['start', 'stop']);
      expect(idFor(calls.last), previous);
      reply.complete(true);
      expect(await started, false);
      await event('text', previous, 'γάτα');
      await event('ended', previous);
      expect(listener.hasSpeech, false);
    },
  );

  test('reports missing native support and can retry', () async {
    messenger.setMockMethodCallHandler(channel, null);
    expect(await listener.start('γάτα', () {}, () {}), false);
    expect(listener.hasSpeech, false);
    mockNative();
    expect(await listener.start('γάτα', () {}, () {}), true);
  });

  test('a superseded start cannot remove the replacement handler', () async {
    final oldReply = Completer<bool>();
    mockNative((call) async {
      if (calls.length == 1) return oldReply.future;
      return true;
    });
    final pending = listener.start('γάτα', () => fail('stale hit'), () {
      fail('stale end');
    });
    final previous = idFor(calls.single);
    final replacement = VoiceListener();
    addTearDown(replacement.dispose);
    var hits = 0;
    expect(await replacement.start('γάτα', () => hits++, () {}), true);
    expect(calls.map((call) => call.method), ['start', 'stop', 'start']);
    expect(idFor(calls[1]), previous);
    final current = idFor(calls.last);
    listener.dispose();
    oldReply.complete(true);
    expect(await pending, false);
    await event('ended', previous);
    await event('text', current, 'γάτα');
    expect(hits, 1);
    await replacement.stop();
  });

  test('a rejected native start invalidates its callbacks', () async {
    mockNative((_) async => false);
    expect(
      await listener.start('γάτα', () => fail('rejected hit'), () {
        fail('rejected end');
      }),
      false,
    );
    final rejected = idFor(calls.single);
    await event('text', rejected, 'γάτα');
    await event('ended', rejected);
    expect(listener.hasSpeech, false);
  });
}
