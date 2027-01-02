import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/round_rules.dart';
import 'package:party_battle/round_ui.dart';
import 'package:party_battle/session.dart';

const _names = ['Έβερεστ', 'Όλυμπος', 'Πάρνηθα'];
const _heights = {'Έβερεστ': 8849, 'Όλυμπος': 2917, 'Πάρνηθα': 1413};

Session _session() => Session(
  game: 'Rank It',
  profile: 'Standard',
  teams: const ['Άλφα', 'Βήτα'],
  players: const [
    ['Α1', 'Α2'],
    ['Β1', 'Β2'],
  ],
  cards: [
    for (var i = 0; i < 2; i++)
      {
        'id': 'rank-$i',
        'level': 'Easy',
        'criterion': 'Ποιο βουνό είναι ψηλότερο;',
        'top': 'Το ψηλότερο',
        'bottom': 'Το χαμηλότερο',
        'direction': 'descending',
        'unit': 'm',
        'evidence': 'Wikidata',
        'items': [
          for (final MapEntry(:key, :value) in _heights.entries)
            {'label': key, 'value': value, 'shown': 'ύψος $value μ.'},
        ],
      },
  ],
  first: 0,
  finish: (_) {},
  seen: (_) {},
);

Future<void> _tap(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.tap(find.text(label));
  await t.pump();
}

Future<void> _start(WidgetTester t) async {
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: QuizGame(session: _session())),
    ),
  );
  await _tap(t, 'Έτοιμοι');
  await _tap(t, 'Έναρξη');
  await t.pump(const Duration(seconds: 3));
}

/// What the players read, apart from the clock.
Iterable<String> _board(WidgetTester t) {
  final clock = find
      .descendant(of: find.byType(RoundTimer), matching: find.byType(Text))
      .evaluate()
      .toSet();
  return find
      .byType(Text)
      .evaluate()
      .where((e) => !clock.contains(e))
      .map((e) => (e.widget as Text).data ?? '');
}

void main() {
  test('a team has 90 seconds, then 120 for five and six options', () {
    expect(
      [for (var i = 0; i < 8; i++) rankItSeconds(i)],
      [90, 90, 90, 90, 120, 120, 120, 120],
    );
  });

  testWidgets('every option is shown by name only, between both ends', (
    t,
  ) async {
    await _start(t);
    for (final name in _names) {
      expect(find.text(name), findsOneWidget);
    }
    final rows = find.byType(ReorderableList);
    expect(
      t.getBottomLeft(find.text('Το ψηλότερο')).dy,
      lessThanOrEqualTo(t.getTopLeft(rows).dy),
    );
    expect(
      t.getTopLeft(find.text('Το χαμηλότερο')).dy,
      greaterThanOrEqualTo(t.getBottomLeft(rows).dy),
    );
    expect(
      find.descendant(of: rows, matching: find.textContaining(RegExp(r'\d'))),
      findsNothing,
    );
    expect(_board(t).where((text) => text.contains('ύψος')), isEmpty);
    expect(find.textContaining('Πηγή'), findsNothing);
  });

  testWidgets('the order stays open for the whole time', (t) async {
    await _start(t);
    await t.pump(const Duration(seconds: 89));
    expect(find.text('Υποβολή'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Έληξε ο χρόνος'), findsOneWidget);
  });

  testWidgets('the review shows the values and which places were right', (
    t,
  ) async {
    await _start(t);
    // One pair swapped: only the lowest mountain is in place.
    for (final (place, name) in const [
      (0, 'Όλυμπος'),
      (1, 'Έβερεστ'),
      (2, 'Πάρνηθα'),
    ]) {
      while (find
          .descendant(
            of: find.byKey(Key('position-$place')),
            matching: find.text(name),
          )
          .evaluate()
          .isEmpty) {
        await t.tap(find.byTooltip('Πάνω • $name'));
        await t.pump();
      }
    }
    await _tap(t, 'Υποβολή');
    expect(find.text('Χωρίς πόντο'), findsOneWidget);
    // The verdict comes before the list, so six options never push it away.
    expect(
      t.getBottomLeft(find.text('Χωρίς πόντο')).dy,
      lessThanOrEqualTo(t.getTopLeft(find.text('Σωστή σειρά')).dy),
    );
    expect(find.text('Πηγή: Wikidata'), findsOneWidget);
    for (final height in _heights.values) {
      expect(find.text('ύψος $height μ.'), findsOneWidget);
    }
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.cancel_outlined), findsNWidgets(2));
    final right = t.getCenter(find.byIcon(Icons.check_circle)).dy;
    expect(t.getCenter(find.text('Πάρνηθα')).dy, closeTo(right, 14));
  });
}
