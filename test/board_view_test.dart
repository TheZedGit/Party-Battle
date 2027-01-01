import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/lan/board.dart';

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
  testWidgets('the phone moves an option with the arrows beside it', (t) async {
    final sent = <String>[];
    Future<void> show(LanBoard board, Iterable<String> actions) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardView(board: board, actions: actions, onAction: sent.add),
        ),
      ),
    );
    await show(_open, ['Κάτω • 1', 'Πάνω • 2', 'Κάτω • 2', 'Πάνω • 3']);
    expect(find.textContaining(RegExp(r'\d')), findsNothing);
    await t.tap(find.byTooltip('Πάνω • Όλυμπος'));
    await t.tap(find.byTooltip('Κάτω • Αίτνα'));
    expect(sent, ['Πάνω • 3', 'Κάτω • 1']);
    IconButton button(String tip) => t.widget(
      find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)),
    );
    expect(button('Πάνω • Αίτνα').onPressed, isNull);
    expect(button('Κάτω • Όλυμπος').onPressed, isNull);

    // A phone without the turn follows along, without arrows.
    await show(_open, const []);
    expect(find.byType(IconButton), findsNothing);
    expect(find.text('Έβερεστ'), findsOneWidget);

    await show(_solved, const ['Κλείδωμα']);
    expect(find.text('8.849 μ.'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });
}
