import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/round_rules.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/quiz.dart';

class _Session implements Session {
  @override
  final String game;
  @override
  final String profile = 'Standard';
  @override
  final int first = 1;
  @override
  final teams = ['Α', 'Β'];
  @override
  final players = [
    ['α1', 'α2'],
    ['β1', 'β2'],
  ];
  final revealed = <Map<String, dynamic>>[];
  @override
  late final List<Map<String, dynamic>> cards;
  List<int>? result;
  _Session(this.game) {
    final path = game == 'Rank It' ? 'rank' : 'quiz';
    cards =
        (jsonDecode(File('content/el/$path.json').readAsStringSync())['cards']
                as List)
            .cast<Map<String, dynamic>>()
            .where((e) => e['profile'] == profile)
            .toList();
  }
  @override
  RowData? get resume => null;
  @override
  void Function(RowData)? get checkpoint => null;
  @override
  void Function(RowData) get seen => revealed.add;
  @override
  void Function(List<int>) get finish =>
      (scores) => result = scores;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Rapid Quiz requires both captains for a changed decision', (
    t,
  ) async {
    final s = _Session('Rapid Quiz');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    await tap(t, 'Έτοιμοι');
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    for (final label in [
      'Χρόνος 10″',
      'Απάντησαν',
      'Λάθος',
      'Αλλαγή απόφασης',
      'Σωστό',
    ]) {
      await tap(t, label);
    }
    final lock = find.widgetWithText(FilledButton, 'Κλείδωμα');
    for (final team in s.teams) {
      expect(t.widget<FilledButton>(lock).onPressed, isNull);
      await tap(t, 'Έγκριση • $team');
    }
    await tap(t, 'Κλείδωμα');
    expect(find.text('Έτοιμοι'), findsNothing);
    expect(find.text('Έναρξη'), findsNothing);
    expect(find.text('Χρόνος 10″'), findsOneWidget);
    expect(s.revealed.length, 2);
  });
  testWidgets('Rapid Fire and buzzer handoffs, expiry, streak and score', (
    t,
  ) async {
    final s = _Session('Rapid Quiz');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    for (int i = 0; i < 15; i++) {
      if (i >= 12) {
        expect(find.text('Έναρξη'), findsNothing);
        await tap(t, 'Έτοιμη ομάδα · ${s.teams.first}');
        expect(find.text('Έναρξη'), findsNothing);
        await tap(t, 'Έτοιμη ομάδα · ${s.teams.last}');
      } else if (i % 3 == 0) {
        await tap(t, 'Έτοιμοι');
      } else {
        expect(find.text('Έτοιμοι'), findsNothing);
      }
      if (i >= 12 || i % 3 == 0) {
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }
      expect(s.revealed.length, i + 1);
      final card = s.revealed.last;
      expect(find.text(card['prompt']), findsOneWidget);
      expect(find.text(card['answer']), findsNothing);
      if (i < 12) {
        expect(card['level'], ['Easy', 'Medium', 'Hard'][i % 3]);
        await tap(t, 'Χρόνος 10″');
      } else {
        expect(card['level'], 'Medium');
        if (i == 14) {
          await t.pump(const Duration(seconds: 10));
        } else {
          await tap(t, 'Α');
          if (i == 13) await t.pump(const Duration(seconds: 5));
        }
      }
      if (i <= 12) {
        await tap(t, 'Απάντησαν');
        await tap(t, 'Σωστό');
      }
      await tap(t, 'Κλείδωμα');
    }
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    expect(t.takeException(), isNull);
    expect(s.result, [14, 12]);
    expect(s.revealed.map((c) => c['repeatKey']).toSet(), hasLength(15));
  });
  testWidgets('Rapid Fire wrong answers and passes reset the streak', (
    t,
  ) async {
    final s = _Session('Rapid Quiz');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: s)),
      ),
    );
    const levels = [
      'Easy',
      'Medium',
      'Easy',
      'Easy',
      'Medium',
      'Easy',
      'Easy',
      'Medium',
      'Hard',
      'Easy',
      'Medium',
      'Hard',
    ];
    for (int i = 0; i < 15; i++) {
      if (i >= 12) {
        expect(find.text('Έναρξη'), findsNothing);
        await tap(t, 'Έτοιμη ομάδα · ${s.teams.first}');
        expect(find.text('Έναρξη'), findsNothing);
        await tap(t, 'Έτοιμη ομάδα · ${s.teams.last}');
      } else if (i % 3 == 0) {
        await tap(t, 'Έτοιμοι');
      } else {
        expect(find.text('Έτοιμοι'), findsNothing);
      }
      if (i >= 12 || i % 3 == 0) {
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
      }
      if (i < levels.length) {
        expect(
          s.revealed.last['level'],
          levels[i],
          reason: 'Question ${i + 1}',
        );
        await tap(t, 'Χρόνος 10″');
      } else {
        await tap(t, s.teams[s.first]);
      }

      if (i == 4 || i >= levels.length) {
        await tap(t, 'Πάσο');
        expect(find.text('Χωρίς πόντο'), findsOneWidget);
      } else {
        await tap(t, 'Απάντησαν');
        await tap(t, i == 1 ? 'Λάθος' : 'Σωστό');
        if (i == 1) expect(find.text('Χωρίς πόντο'), findsOneWidget);
      }
      await tap(t, 'Κλείδωμα');
    }
    expect(s.result, [8, 8]);
  });
  testWidgets(
    'Rank It never starts solved, auto-submits, accepts full order only',
    (t) async {
      final s = _Session('Rank It');
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: QuizGame(session: s)),
        ),
      );
      for (int i = 0; i < 8; i++) {
        await tap(t, 'Έτοιμοι');
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        final card = s.revealed.last;
        final items = List.of(card['items'] as List)
          ..sort((a, b) => a['value'].compareTo(b['value']) as int);
        if (card['direction'] == 'descending')
          items.setAll(0, items.reversed.toList());
        expect(items.length, 3 + i ~/ 2);
        if (i.isEven) {
          await t.pump(Duration(seconds: rankItSeconds(i)));
        } else {
          for (int pos = 0; pos < items.length; pos++) {
            final label = items[pos]['label'] as String;
            final up = find.byTooltip('Πάνω • $label');
            for (int k = 0; k < items.length; k++) {
              if (find
                  .descendant(
                    of: find.byKey(Key('position-$pos')),
                    matching: find.text(label),
                  )
                  .evaluate()
                  .isNotEmpty)
                break;
              await t.ensureVisible(up);
              await t.tap(up);
              await t.pump();
            }
          }
          await tap(t, 'Υποβολή');
        }
        await tap(t, 'Κλείδωμα');
      }
      expect(s.result, [5, 5]);
    },
  );
}

Future<void> tap(WidgetTester t, String label) async {
  final f = find.text(label);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pump();
}
