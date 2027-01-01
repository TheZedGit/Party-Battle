import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/session.dart';

class Fixture implements Session {
  Fixture(this.game, [this.profile = 'Standard']);
  @override
  final String game, profile;
  @override
  int get first => 0;
  @override
  List<String> get teams => ['Άλφα', 'Βήτα'];
  @override
  List<List<String>> get players => [
    ['Α1', 'Α2'],
    ['Β1', 'Β2'],
  ];
  @override
  late final List<Map<String, dynamic>> cards =
      (jsonDecode(
                File(
                  'content/el/${game == 'Head Guess' ? 'head' : 'actions'}.json',
                ).readAsStringSync(),
              )['cards']
              as List)
          .cast<Map<String, dynamic>>()
          .where(
            (c) =>
                (c['game'] ?? game) == game &&
                (c['profile'] ?? profile) == profile,
          )
          .toList();
  final revealed = <String>[];
  List<int>? result;
  @override
  RowData? get resume => null;
  @override
  void Function(RowData)? get checkpoint => null;
  @override
  void Function(RowData) get seen =>
      (c) => revealed.add(c['id']);
  @override
  void Function(List<int>) get finish =>
      (scores) => result = scores;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  Future<void> open(WidgetTester t, Fixture s) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ActionGame(session: s)),
      ),
    );
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pump();
  }

  Future<void> start(WidgetTester t) async {
    await tap(t, 'Έτοιμος');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
  }

  testWidgets(
    'Head Guess cycles cards, scores once per tap, and rotates ABBA',
    (t) async {
      final s = Fixture('Head Guess');
      await open(t, s);
      for (final name in ['Α1', 'Β1', 'Β2', 'Α2']) {
        expect(find.text(name), findsOneWidget);
        await start(t);
        await t.tap(find.text('Σωστό'));
        await t.tap(find.text('Σωστό'));
        await t.pump();
        await tap(t, 'Πάσο');
        await tap(t, 'Παράβαση');
        await t.pump(const Duration(seconds: 90));
        await tap(t, 'Κλείδωμα σκορ');
      }
      expect(s.result, [4, 4]);
      expect(s.revealed.toSet().length, 16);
    },
  );
  testWidgets('Head Guess names the kind and halves a card after help', (
    t,
  ) async {
    final s = Fixture('Head Guess');
    await open(t, s);
    await start(t);
    Map<String, dynamic> card() =>
        s.cards.firstWhere((c) => c['id'] == s.revealed.last);
    OutlinedButton help() =>
        t.widget(find.widgetWithText(OutlinedButton, 'Βοήθεια · μία λέξη'));
    expect(find.text(card()['target']), findsOneWidget);
    expect(find.textContaining(card()['kind']), findsOneWidget);
    expect(help().onPressed, isNotNull);
    await tap(t, 'Βοήθεια · μία λέξη');
    expect(find.text('Δόθηκε βοήθεια · αξίζει +1'), findsOneWidget);
    expect(find.text('Βοήθεια · μία λέξη'), findsNothing);
    await tap(t, 'Σωστό');
    // The next card has its own help.
    expect(help().onPressed, isNotNull);
    await tap(t, 'Σωστό');
    await t.pump(const Duration(seconds: 90));
    expect(find.text('Άλφα  ·  +3'), findsOneWidget);
    await tap(t, 'Κλείδωμα σκορ');
    expect(find.textContaining('Άλφα  3'), findsOneWidget);
  });
  testWidgets('Charades delays twist and blocks early credit', (t) async {
    final s = Fixture('Charades');
    await open(t, s);
    for (int i = 0; i < 6; i++) {
      await start(t);
      if (i == 2 || i == 3) {
        final twist = s.cards.firstWhere(
          (c) => c['id'] == s.revealed.last,
        )['twist'];
        expect(find.text(twist), findsNothing);
        await t.pump(const Duration(seconds: 14));
        expect(find.text(twist), findsNothing);
        await t.pump(const Duration(seconds: 1));
        expect(find.text(twist), findsOneWidget);
      }
      await tap(t, 'Σωστό');
      await tap(t, 'Κλείδωμα σκορ');
    }
    expect(s.result, [6, 6]);
    expect(s.revealed.toSet().length, 6);
  });
  testWidgets('Ten Seconds reads first, only trailing opponents rebound once', (
    t,
  ) async {
    final s = Fixture('Ten Seconds');
    await open(t, s);
    for (int i = 0; i < 8; i++) {
      await start(t);
      await t.pump(const Duration(seconds: 15));
      await tap(t, 'Έναρξη 10″');
      if (i == 0) {
        await tap(t, 'Τρεις σωστές');
      } else {
        await t.pump(const Duration(seconds: 10));
      }
      await tap(t, 'Κλείδωμα σκορ');
      // A leads by 2, B gets the rebound on A's next misses.
      if (i == 3 || i == 5) {
        expect(find.text('Comeback Rebound'), findsOneWidget);
        await tap(t, 'Έναρξη 30″');
        await tap(t, 'Σωστό');
        await tap(t, 'Κλείδωμα σκορ');
      }
    }
    expect(s.result, [2, 2]);
    expect(s.revealed.length, 8);
  });
}
