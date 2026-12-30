import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/round_ui.dart';
import 'package:party_battle/session.dart';

void main() {
  testWidgets('warns during the last five seconds and keeps timer text', (
    tester,
  ) async {
    Future<void> show(int seconds, {bool showSecondsMark = true}) {
      return tester.pumpWidget(
        MaterialApp(
          home: RoundTimer(seconds: seconds, showSecondsMark: showSecondsMark),
        ),
      );
    }

    await show(6);
    expect(find.text('6″'), findsOneWidget);
    expect(find.byIcon(Icons.access_time), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);

    await show(5);
    expect(find.text('5″'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

    await show(3, showSecondsMark: false);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('Rapid Fire warns during play and removes the timer at expiry', (
    tester,
  ) async {
    final session = Session(
      game: 'Rapid Quiz',
      profile: 'Standard',
      first: 0,
      teams: const ['Α', 'Β'],
      players: const [
        ['Άννα'],
        ['Βάσω'],
      ],
      cards: const [
        {'level': 'Easy', 'prompt': 'Πόσο κάνουν 2 + 2;', 'answer': '4'},
      ],
      finish: (_) {},
      seen: (_) {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuizGame(session: session)),
      ),
    );

    Future<void> tap(String text) async {
      final label = find.text(text);
      await tester.ensureVisible(label);
      await tester.tap(label);
      await tester.pump();
    }

    await tap('Έτοιμοι');
    await tap('Έναρξη');
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tap('Χρόνος 10″');
    expect(find.text('10″'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text('5″'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(RoundTimer), findsNothing);
    expect(find.text('Έληξε ο χρόνος'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('timer fits scaled text on a narrow board in $brightness', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: const Center(
                child: SizedBox(width: 224, child: RoundTimer(seconds: 5)),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final digits = tester.widget<Text>(find.text('5″'));
      expect(digits.style!.fontSize, greaterThanOrEqualTo(28));
      final color = digits.style!.color!;
      final decoration =
          tester
                  .widgetList<DecoratedBox>(
                    find.descendant(
                      of: find.byType(RoundTimer),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .single
                  .decoration
              as BoxDecoration;
      final luminances = [
        color.computeLuminance(),
        decoration.color!.computeLuminance(),
      ]..sort();
      expect(
        (luminances.last + 0.05) / (luminances.first + 0.05),
        greaterThan(4.5),
      );
    });
  }
}
