import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/judge.dart';

void main() {
  const channel = MethodChannel('party_battle/judge');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final calls = <MethodCall>[];
  Future<Object?> Function(MethodCall)? intercept;
  Future<int> Function()? uptime;

  setUp(() {
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    calls.clear();
    intercept = null;
    uptime = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'uptime')
        return uptime == null ? 123456 : await uptime!();
      calls.add(call);
      return intercept == null ? true : await intercept!(call);
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> event(
    String method,
    String id, [
    String? text,
    Object? alternatives,
  ]) {
    final complete = Completer<void>();
    messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, {
          'id': id,
          if (text != null) 'text': text,
          if (alternatives != null) 'alternatives': alternatives,
        }),
      ),
      (ByteData? _) => complete.complete(),
    );
    return complete.future;
  }

  Widget app(
    String card, {
    int seconds = 10,
    Duration Function()? lease,
    String game = 'Wordplay',
  }) => MaterialApp(
    home: Scaffold(
      body: JudgePanel(
        card: card,
        game: game,
        words: const ['Θάλασσα', 'Άγιος Νικόλαος'],
        seconds: seconds,
        leaseRemaining: lease,
      ),
    ),
  );

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.text('Έναρξη μικροφώνου'));
    await tester.pump();
  }

  testWidgets('explicit start and only whole Greek words or phrases', (
    tester,
  ) async {
    await tester.pumpWidget(app('a'));
    expect(calls, isEmpty);
    await start(tester);
    final id = calls.single.arguments['id'] as String;
    expect(calls.single.arguments['ms'], 10000);
    await event('text', id, 'θαλασσοπούλι και Άγιος ΝικολαοςΧ');
    await tester.pump();
    expect(find.textContaining('Εντοπίστηκε'), findsNothing);
    await event('text', id, 'άγιοσ, νικόλαοσ μυστική πρόταση');
    await tester.pump();
    expect(find.text('Εντοπίστηκε: Άγιος Νικόλαος'), findsOneWidget);
    expect(find.textContaining('Πιθανή λέξη'), findsNothing);
    expect(find.textContaining('μυστική'), findsNothing);
    await event('ended', id);
    await tester.pump();
    expect(find.text('Έναρξη μικροφώνου'), findsOneWidget);
  });

  testWidgets('card changes invalidate text and wait for teardown', (
    tester,
  ) async {
    await tester.pumpWidget(app('a'));
    await start(tester);
    final id = calls.single.arguments['id'] as String;
    final teardown = Completer<bool>();
    intercept = (call) async => call.method == 'stop' ? teardown.future : true;
    await tester.pumpWidget(app('b'));
    await event('text', id, 'Θάλασσα');
    await tester.pump();
    expect(find.textContaining('Εντοπίστηκε'), findsNothing);
    await start(tester);
    expect(calls.map((call) => call.method), ['start', 'stop']);
    teardown.complete(true);
    await tester.pump();
    expect(calls.map((call) => call.method), ['start', 'stop', 'start']);
    expect(calls.last.arguments['id'], isNot(id));
    await tester.pumpWidget(const SizedBox());
    expect(calls.last.method, 'stop');
  });

  testWidgets('only current Wordplay sessions consider final alternatives', (
    t,
  ) async {
    const alternatives = ['η ΘΑΛΑΣΣΑ', 'στη θάλασσα'];
    await t.pumpWidget(app('a'));
    await start(t);
    final oldId = calls.last.arguments['id'] as String;
    expect(calls.last.arguments['wordplay'], true);

    await t.pumpWidget(app('b'));
    await start(t);
    final currentId = calls.last.arguments['id'] as String;
    await event('text', oldId, 'άλλη φράση', alternatives);
    await event('text', currentId, 'άλλη φράση', ['η θάλασσα', 'η ΘΑΛΑΣΣΑ!']);
    await event('text', currentId, 'άλλη φράση', ['η θάλασσα']);
    await event('text', currentId, 'άλλη φράση', [
      'η θάλασσα',
      'Άγιος Νικόλαος',
    ]);
    await t.pump();
    expect(find.textContaining('Εντοπίστηκε'), findsNothing);
    expect(find.textContaining('Πιθανή λέξη'), findsNothing);
    await event('text', currentId, 'άλλη φράση', alternatives);
    await t.pump();
    expect(find.text('Πιθανή λέξη: Θάλασσα'), findsOneWidget);
    expect(find.text('Εντοπίστηκε: Θάλασσα'), findsNothing);
    expect(find.textContaining('στη θάλασσα'), findsNothing);

    await t.pumpWidget(app('b', game: 'Head Guess'));
    await start(t);
    final otherId = calls.last.arguments['id'] as String;
    expect(calls.last.arguments.containsKey('wordplay'), false);
    await event('text', otherId, 'άλλη φράση', alternatives);
    await t.pump();
    expect(find.text('Αναγνωρίστηκε η λέξη.'), findsNothing);
    await event('text', otherId, 'θάλασσα', alternatives);
    await t.pump();
    expect(find.text('Αναγνωρίστηκε η λέξη.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('denied start displays manual fallback', (tester) async {
    intercept = (_) async => false;
    await tester.pumpWidget(app('a'));
    await start(tester);
    expect(find.textContaining('Χειροκίνητος έλεγχος'), findsOneWidget);
  });

  testWidgets('manual stop cancels a pending microphone start', (tester) async {
    final pending = Completer<bool>();
    intercept = (call) async => call.method == 'start' ? pending.future : true;
    await tester.pumpWidget(app('a'));
    await start(tester);
    expect(find.text('Ενεργοποίηση μικροφώνου…'), findsOneWidget);
    await tester.tap(find.text('Διακοπή μικροφώνου'));
    await tester.pump();
    expect(calls.map((call) => call.method), ['start', 'stop']);
    pending.complete(true);
    await tester.pump();
    expect(find.text('Το μικρόφωνο ακούει'), findsNothing);
    expect(find.text('Έναρξη μικροφώνου'), findsOneWidget);
  });

  testWidgets('lifecycle and deadline stop the microphone', (tester) async {
    await tester.pumpWidget(app('a', seconds: 1));
    await start(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(calls.last.method, 'stop');
    await start(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(calls.map((call) => call.method), [
      'start',
      'stop',
      'start',
      'stop',
    ]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('remote lease caps start and renews until expired', (
    tester,
  ) async {
    var remaining = Duration.zero;
    Duration lease() => remaining;
    await tester.pumpWidget(app('a', lease: lease));
    await start(tester);
    expect(calls, isEmpty);
    remaining = const Duration(milliseconds: 1500);
    await start(tester);
    expect(calls.single.arguments['ms'], 1500);
    remaining = const Duration(milliseconds: 2000);
    await tester.pumpWidget(app('a', lease: lease));
    expect(calls.last.method, 'renew');
    expect(calls.last.arguments['ms'], 2000);
    await tester.pump(const Duration(milliseconds: 2000));
    expect(calls.last.method, 'stop');
  });

  testWidgets('queued grants expire at a fixed native monotonic deadline', (
    tester,
  ) async {
    var left = const Duration(seconds: 2);
    final sample = Completer<int>();
    uptime = () => sample.future;
    await tester.pumpWidget(app('a', lease: () => left));
    await start(tester);
    expect(calls, isEmpty);
    left = const Duration(milliseconds: 1100);
    sample.complete(50000);
    await tester.pump();
    expect(calls.single.arguments['deadline'], 51100);
    uptime = null;
    await tester.pumpWidget(app('a', lease: () => left));
    await tester.pump();
    expect(calls.last.arguments['deadline'], 124556);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed stop is retried before another card starts', (
    tester,
  ) async {
    var stops = 0;
    intercept = (call) async => call.method != 'stop' || ++stops > 1;
    await tester.pumpWidget(app('a'));
    await start(tester);
    await tester.pumpWidget(app('b'));
    await start(tester);
    expect(calls.map((c) => c.method), ['start', 'stop', 'stop', 'start']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a rejected native renewal stops and shows manual fallback', (
    tester,
  ) async {
    intercept = (call) async => call.method != 'renew';
    const remaining = Duration(seconds: 2);
    await tester.pumpWidget(app('a', lease: () => remaining));
    await start(tester);
    await tester.pumpWidget(app('a', lease: () => remaining));
    await tester.pump();
    expect(calls.map((call) => call.method), ['start', 'renew', 'stop']);
    expect(find.textContaining('Χειροκίνητος έλεγχος'), findsOneWidget);
  });
  testWidgets(
    'Bundled Wordplay card shows the original term only for active forms',
    (t) async {
      final pack = jsonDecode(
        File('content/el/wordplay.json').readAsStringSync(),
      );
      Future<String> open(String profile, [String target = 'ποδήλατο']) async {
        final card = (pack['cards'] as List).singleWhere(
          (c) => c['target'] == target,
        );
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JudgePanel(
                card: profile,
                seconds: 60,
                words: [
                  card['target'] as String,
                  ...List<String>.from(card['profiles'][profile]).take(3),
                ],
              ),
            ),
          ),
        );
        await t.pump();
        await start(t);
        return calls.lastWhere((c) => c.method == 'start').arguments['id']
            as String;
      }

      final session = await open('Standard');
      for (final text in ['κόβω το ρόδι', 'ένα ροδάκινο', 'οι καρέκλες']) {
        await event('text', session, text);
        await t.pump();
        expect(find.textContaining('Εντοπίστηκε'), findsNothing);
      }
      await event('text', session, 'έχει δύο ΡΟΔΕΣ στον δρόμο');
      await t.pump();
      expect(find.text('Εντοπίστηκε: ρόδα'), findsOneWidget);
      expect(find.textContaining('δρόμο'), findsNothing);
      await event('ended', session);
      await t.pump();
      final other = await open('Casual');
      await event('text', session, 'ποδήλατα');
      await event('text', other, 'με τα ροδάκια');
      await t.pump();
      expect(find.textContaining('Εντοπίστηκε'), findsNothing);
      await event('text', other, 'βόλτα με ποδήλατα');
      await t.pump();
      expect(find.text('Εντοπίστηκε: ποδήλατο'), findsOneWidget);
      await event('ended', other);
      await t.pump();
      final overlap = await open('Competitive', 'κλειδί');
      await event('text', overlap, 'έσπασε η κλειδαριά');
      await t.pump();
      expect(find.text('Εντοπίστηκε: κλειδαριά'), findsOneWidget);
      await event('ended', overlap);
      await t.pump();
    },
  );
}
