import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/hub.dart';
import 'package:material_ui/material_ui.dart';

class Probe extends StatefulWidget {
  const Probe({super.key});
  @override
  State<Probe> createState() => _ProbeState();
}

class _ProbeState extends State<Probe> with RoundClock<Probe> {
  int calls = 0;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => startClock(3, () => setState(() => calls++)),
    child: Text('$seconds/$calls'),
  );
}

void main() {
  testWidgets(
    'a backgrounded game hides the target and pauses before resuming',
    (t) async {
      final session = Session(
        game: 'Head Guess',
        profile: 'Standard',
        teams: ['Α', 'Β'],
        players: [
          ['Α1', 'Α2'],
          ['Β1', 'Β2'],
        ],
        cards: [
          {'id': 'one', 'target': 'Λιοντάρι', 'kind': 'ζώο'},
        ],
        first: 0,
        finish: (_) {},
        seen: (_) {},
      );
      await t.pumpWidget(MaterialApp(home: SessionTable(session: session)));
      for (final button in ['Έτοιμος', 'Έναρξη']) {
        await t.tap(find.text(button));
        await t.pump();
      }
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Λιοντάρι'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 50));
      expect(find.text('Σε παύση'), findsOneWidget);
      await t.tap(find.text('Συνέχεια'));
      await t.pump();
      expect(find.text('Λιοντάρι'), findsOneWidget);
      await t.pump(const Duration(seconds: 90));
      expect(find.text('Ανασκόπηση'), findsOneWidget);
    },
  );
  testWidgets('pauses and resumes with fractional seconds, fires once', (
    t,
  ) async {
    Widget view(bool active) => MaterialApp(
      home: TickerMode(enabled: active, child: const Probe()),
    );
    await t.pumpWidget(view(true));
    await t.tap(find.byType(TextButton));
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('2/0'), findsOneWidget);
    await t.pumpWidget(view(false));
    await t.pump(const Duration(seconds: 9));
    expect(find.text('2/0'), findsOneWidget);
    await t.pumpWidget(view(true));
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('0/1'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(find.text('0/1'), findsOneWidget);
  });
}
