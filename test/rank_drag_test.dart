import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/session.dart';

const _labels = ['ένα', 'δύο', 'τρία'];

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
        'criterion': 'Από το μικρότερο',
        'direction': 'ascending',
        'unit': '',
        'items': [
          for (var k = 0; k < _labels.length; k++)
            {'label': _labels[k], 'value': k + 1},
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

Future<void> _start(WidgetTester t, {ValueNotifier<bool>? running}) async {
  final on = running ?? ValueNotifier(true);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: on,
          builder: (_, enabled, child) =>
              TickerMode(enabled: enabled, child: child!),
          child: QuizGame(session: _session()),
        ),
      ),
    ),
  );
  await _tap(t, 'Έτοιμοι');
  await _tap(t, 'Έναρξη');
  await t.pump(const Duration(seconds: 3));
}

/// The order the rules see, independent of any row still in flight.
List<String> _order(WidgetTester t) => t
    .widget<LanFrame>(find.byType(LanFrame))
    .secret!
    .split('\n')
    .skip(1)
    .map((line) => line.split('. ').last)
    .toList();

Finder _grip(int row) => find.descendant(
  of: find.byKey(Key('position-$row')),
  matching: find.byIcon(Icons.drag_indicator),
);

Future<TestGesture> _lift(
  WidgetTester t,
  Finder from,
  int rows, {
  Duration hold = Duration.zero,
}) async {
  final height =
      t.getCenter(find.byKey(const Key('position-1'))).dy -
      t.getCenter(find.byKey(const Key('position-0'))).dy;
  final finger = await t.startGesture(t.getCenter(from));
  await t.pump(hold);
  for (var i = 0; i < 10; i++) {
    await finger.moveBy(Offset(0, height * rows * 1.1 / 10));
    await t.pump(const Duration(milliseconds: 20));
  }
  return finger;
}

Future<void> _drag(WidgetTester t, int row, int by) async {
  final finger = await _lift(t, _grip(row), by);
  await finger.up();
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('dragging the grip moves a row down and up', (t) async {
    await _start(t);
    final before = _order(t);
    await _drag(t, 0, 2);
    expect(_order(t), [before[1], before[2], before[0]]);
    await _drag(t, 2, -2);
    expect(_order(t), before);
  });

  testWidgets('a full order made by dragging scores', (t) async {
    await _start(t);
    for (var row = 0; row < _labels.length; row++) {
      final at = _order(t).indexOf(_labels[row]);
      if (at != row) await _drag(t, at, row - at);
    }
    expect(_order(t), _labels);
    await _tap(t, 'Υποβολή');
    expect(find.text('Σωστά!  +1'), findsOneWidget);
  });

  testWidgets('holding the label also lifts the row', (t) async {
    await _start(t);
    final before = _order(t);
    final finger = await _lift(
      t,
      find.text(before[0]),
      2,
      hold: kLongPressTimeout + const Duration(milliseconds: 50),
    );
    await finger.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(_order(t), [before[1], before[2], before[0]]);
  });

  testWidgets('a row dropped right before submitting counts', (t) async {
    await _start(t);
    // Leave exactly one drag to solve the order.
    while (_order(t).join() != 'τρίαέναδύο') {
      final order = _order(t);
      final want = ['τρία', 'ένα', 'δύο'];
      final row = List.generate(
        3,
        (i) => i,
      ).firstWhere((i) => order[i] != want[i]);
      await t.tap(find.byTooltip('Πάνω • ${want[row]}'));
      await t.pump();
    }
    final finger = await _lift(t, _grip(0), 2);
    await finger.up();
    await t.tap(find.text('Υποβολή'));
    await t.pump();
    expect(find.text('Σωστά!  +1'), findsOneWidget);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('time running out drops a row that is still held', (t) async {
    await _start(t);
    final finger = await _lift(t, _grip(0), 2);
    await t.pump(const Duration(seconds: 30));
    await t.pump();
    expect(find.text('Έληξε ο χρόνος'), findsOneWidget);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    await finger.up();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('a pause puts a held row back', (t) async {
    final running = ValueNotifier(true);
    await _start(t, running: running);
    final label = find.byTooltip(RegExp('^Πάνω • '));
    final finger = await _lift(t, _grip(0), 2);
    running.value = false;
    await t.pump();
    await t.pump();
    // The lifted copy lives above the pause cover, so it must be gone.
    expect(label, findsNWidgets(3));
    for (final item in _labels) {
      expect(
        find.ancestor(of: find.text(item), matching: find.byType(QuizGame)),
        findsOneWidget,
      );
    }
    await finger.up();
    running.value = true;
    await t.pump();
    final before = _order(t);
    await t.pump(const Duration(seconds: 1));
    expect(_order(t), before);
  });

  testWidgets('a second drag right after the first keeps both moves', (
    t,
  ) async {
    await _start(t);
    final before = _order(t);
    final first = await _lift(t, _grip(0), 2);
    await first.up();
    await t.pump(const Duration(milliseconds: 30));
    final second = await _lift(t, _grip(0), 1);
    await second.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(_order(t), [before[2], before[1], before[0]]);
  });

  testWidgets('a drag that starts during a pause is refused', (t) async {
    // On a board that scrolls, a touch lifts the row only once it moves.
    await t.binding.setSurfaceSize(const Size(360, 300));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final running = ValueNotifier(true);
    await _start(t, running: running);
    final before = _order(t);
    final finger = await t.startGesture(t.getCenter(_grip(0)));
    running.value = false;
    await t.pump();
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(0, 12));
      await t.pump(const Duration(milliseconds: 20));
    }
    for (final item in _labels) {
      expect(
        find.ancestor(of: find.text(item), matching: find.byType(QuizGame)),
        findsOneWidget,
      );
    }
    await finger.up();
    running.value = true;
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(_order(t), before);
  });

  testWidgets('a move from another phone cancels a held row', (t) async {
    await _start(t);
    final before = _order(t);
    final finger = await _lift(t, _grip(0), 2);
    t.widget<LanFrame>(find.byType(LanFrame)).actions['Πάνω • 3']!();
    await t.pump();
    await finger.up();
    await t.pump(const Duration(milliseconds: 400));
    expect(_order(t), [before[0], before[2], before[1]]);
  });
}
