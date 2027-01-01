import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/tournament.dart';
import 'package:party_battle/tournament_flow.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/settings.dart';

const _feedback = MethodChannel('party_battle/feedback');

void main() {
  final cues = <String>[];

  setUp(() {
    cues.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_feedback, (call) async {
          if (call.method == 'play') cues.add(call.arguments['cue'] as String);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_feedback, null);
  });

  testWidgets('Rapid Quiz stays silent on pass and cues an explicit miss', (
    t,
  ) async {
    final deck = Deck.fromJson(
      (await t.runAsync(
        () => rootBundle.loadString('content/el/wordplay.json'),
      ))!,
    );
    final bank = (await t.runAsync(Catalog.load))!;
    await t.pumpWidget(PartyBattle(deck: deck, catalog: bank));
    for (final name in ['Rapid Quiz', 'continue', 'play']) {
      final target = find.byKey(Key(name));
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
    }
    Future<void> press(String label) async {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pump();
    }

    for (final skip in [true, false]) {
      if (skip) {
        await press('Έτοιμοι');
        await press('Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }
      await press('Χρόνος 10″');
      if (skip) {
        await press('Πάσο');
        expect(cues, isEmpty);
        await press('Κλείδωμα');
      } else {
        await press('Απάντησαν');
        await press('Λάθος');
        expect(cues, ['wrong']);
      }
    }
  });

  testWidgets('Head Guess emits cues for accepted decisions and expiry', (
    tester,
  ) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    final session = Session(
      game: 'Head Guess',
      profile: 'Standard',
      teams: const ['Άλφα', 'Βήτα'],
      players: const [
        ['Α1', 'Α2'],
        ['Β1', 'Β2'],
      ],
      cards: const [
        {'id': 'lion', 'target': 'Λιοντάρι', 'kind': 'ζώο'},
        {'id': 'cat', 'target': 'Γάτα', 'kind': 'ζώο'},
        {'id': 'dog', 'target': 'Σκύλος', 'kind': 'ζώο'},
        {'id': 'fox', 'target': 'Αλεπού', 'kind': 'ζώο'},
      ],
      first: 0,
      finish: (_) {},
      seen: (_) {},
    );

    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: MaterialApp(home: SessionTable(session: session)),
      ),
    );
    for (final label in ['Έτοιμος', 'Έναρξη']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 3));
    expect(cues, isEmpty);
    for (final label in ['Σωστό', 'Πάσο', 'Παράβαση']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(cues, ['correct', 'wrong']);

    await tester.pump(const Duration(seconds: 90));
    await tester.pump(const Duration(seconds: 10));
    expect(cues, ['correct', 'wrong', 'timeout']);
  });

  testWidgets('a five second clock warns once after starting or resuming', (
    tester,
  ) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    await settings.setFinalVibration(true);
    Widget view(bool active) => SettingsScope(
      controller: settings,
      child: MaterialApp(
        home: TickerMode(enabled: active, child: const _ClockProbe()),
      ),
    );
    await tester.pumpWidget(view(true));
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(cues, ['warning']);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(view(false));
    await tester.pump(const Duration(seconds: 9));
    expect(cues, ['warning']);
    expect(find.text('3'), findsOneWidget);

    await tester.pumpWidget(view(true));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('0'), findsOneWidget);
    expect(cues, ['warning']);
  });

  testWidgets('Wordplay counts feedback once across pause and review', (
    tester,
  ) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    await settings.setFinalVibration(true);
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final game = MatchGame(deck, deck.categories.take(3).toSet(), 'Standard');
    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: MaterialApp(
          home: TableGame(
            game: game,
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α1', 'Α2'],
              ['Β1', 'Β2'],
            ],
            onExit: () {},
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Έτοιμος'));
    await _tap(tester, find.text('Έναρξη'));
    await tester.pump(const Duration(seconds: 3));
    expect(cues, isEmpty);
    await _tap(tester, find.text('Σωστό'));
    await _tap(tester, find.text('Παράβαση'));
    await _tap(tester, find.text('Πάσο'));
    await tester.pump(const Duration(seconds: 55));
    expect(cues, ['correct', 'wrong', 'warning']);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 10));
    expect(cues, ['correct', 'wrong', 'warning']);
    await _tap(tester, find.text('Συνέχεια'));
    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, find.text('Κλείδωμα σκορ'));
    expect(cues, ['correct', 'wrong', 'warning', 'timeout']);
  });

  testWidgets('an earned tournament card cues once at the recap', (
    tester,
  ) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    final catalog = await tester.runAsync(Catalog.load);
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: MaterialApp(
          home: TournamentFlow(deck: deck, catalog: catalog!),
        ),
      ),
    );
    Future<void> tapKey(String key) async {
      await _tap(tester, find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    for (final game in ['Head Guess', 'Ten Seconds', 'Rank It']) {
      await tapKey('tournament-select-$game');
    }
    for (var i = 0; i < 3; i++) {
      await tapKey('tournament-next');
    }
    await tapKey('tournament-contract-0');
    await tapKey('tournament-next');
    final table = tester.widget<SessionTable>(find.byType(SessionTable));
    final tournament = tester
        .widget<TournamentScope>(find.byType(TournamentScope))
        .tournament;
    for (var i = 0; i < 4; i++) {
      await _tap(tester, find.text('Έτοιμος'));
      await _tap(tester, find.text('Έναρξη'));
      await tester.pump(const Duration(seconds: 3));
      await _tap(tester, find.text('Σωστό'));
      await tester.pump(const Duration(seconds: 90));
      expect(cues.where((cue) => cue == 'reward'), isEmpty);
      await _tap(tester, find.text('Κλείδωμα σκορ'));
    }

    expect(tournament.cards, [true, false]);
    table.session.finish([2, 2]);
    await tester.pumpAndSettle();
    expect(cues.where((cue) => cue == 'reward'), ['reward']);
  });

  testWidgets('power cue follows confirmed consumption', (tester) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    final tournament =
        Tournament(
            games: const ['Head Guess', 'Ten Seconds', 'Rank It'],
            profile: 'Standard',
            teams: const ['Άλφα', 'Βήτα'],
            players: const [
              ['Α1', 'Α2'],
              ['Β1', 'Β2'],
            ],
            first: 0,
          )
          ..begin([true, false])
          ..settle(0, 0, 1)
          ..settle(1, 0, 1)
          ..complete([2, 0])
          ..advance()
          ..begin([false, false]);
    var starts = 0;
    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: MaterialApp(
          home: TournamentScope(
            tournament: tournament,
            child: Scaffold(
              body: PowerStart(
                attempt: 0,
                teams: const [0],
                onStart: () {
                  starts++;
                },
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> tap(Key key) async {
      await _tap(tester, find.byKey(key));
      await tester.pumpAndSettle();
    }

    await tap(PowerStart.startKey);
    await tap(PowerStart.handoffConfirmKey);
    await tap(PowerStart.useKey);
    expect(cues, isEmpty);
    await tap(PowerStart.revealConfirmKey);
    expect(cues, ['power']);
    expect(tournament.cards, [false, false]);
    expect(starts, 1);
    await tester.pump();
    expect(cues, ['power']);
  });
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
}

class _ClockProbe extends StatefulWidget {
  const _ClockProbe();

  @override
  State<_ClockProbe> createState() => _ClockProbeState();
}

class _ClockProbeState extends State<_ClockProbe> with RoundClock<_ClockProbe> {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () => startClock(5, () {}, warn: true),
        child: const Text('Start'),
      ),
      Text('$seconds'),
    ],
  );
}
