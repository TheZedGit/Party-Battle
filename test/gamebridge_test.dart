import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/session.dart';

Session session(String game, List<RowData> cards) => Session(
  game: game,
  profile: 'Standard',
  teams: const ['Άλφα', 'Βήτα'],
  players: const [
    ['Α1', 'Α2'],
    ['Β1', 'Β2'],
  ],
  cards: cards,
  first: 0,
  finish: (_) {},
  seen: (_) {},
);

void main() {
  testWidgets(
    'Head Guess hides the answer from the guesser and pauses on disconnect',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionTable(
            session: session('Head Guess', [
              {'target': 'Μυστικό', 'kind': 'ζώο', 'id': 'first'},
              {'target': 'Επόμενο', 'kind': 'ποτό', 'id': 'second'},
            ]),
          ),
        ),
      );
      LanFrame frame() => tester.widget<LanFrame>(find.byType(LanFrame));

      expect(frame().secret, isNull);
      expect(frame().judgeSecret, isNull);
      frame().actions['Έτοιμος']!();
      await tester.pump();
      frame().actions['Έναρξη']!();
      await tester.pump();
      expect(frame().seconds, 3);
      await tester.pump(const Duration(seconds: 3));

      expect(frame().active, 0);
      expect(frame().secret, isNull);
      expect(frame().prompt, 'Τι είμαι; · ζώο · +2');
      expect(frame().judgeSecret, 'Μυστικό');
      final oldHelp = frame().judgeActions['Βοήθεια · μία λέξη']!;
      oldHelp();
      await tester.pump();
      expect(frame().prompt, 'Τι είμαι; · ζώο · +1');
      expect(frame().judgeActions, isNot(contains('Βοήθεια · μία λέξη')));
      final oldMark = frame().judgeActions['Σωστό']!;
      oldMark();
      oldMark();
      await tester.pump();
      expect(frame().judgeSecret, 'Επόμενο');
      oldHelp();
      await tester.pump();
      expect(frame().prompt, 'Τι είμαι; · ποτό · +2');
      expect(frame().scores, [0, 0]);

      frame().onDisconnect!();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(frame().paused, isTrue);
      expect(frame().seconds, 90);
      expect(frame().judgeSecret, isNull);
      expect(frame().actions, isEmpty);
      expect(frame().judgeActions, isEmpty);

      await tester.tap(find.text('Συνέχεια'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 90));
      expect(frame().phase, 'review');
      expect(frame().scores, [0, 0]);
      frame().judgeActions['Κλείδωμα σκορ']!();
      await tester.pump();
      expect(frame().scores, [1, 0]);
    },
  );

  testWidgets(
    'Rapid Fire gives the reader the key and starts on the judge command',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionTable(
            session: session('Rapid Quiz', [
              {
                'id': 'rapid-easy',
                'level': 'Easy',
                'prompt': 'Ποια είναι η πρωτεύουσα της Ελλάδας;',
                'answer': 'Αθήνα',
                'aliases': ['Αθήναι'],
              },
              {
                'id': 'rapid-medium',
                'level': 'Medium',
                'prompt': 'Επόμενη ερώτηση',
                'answer': 'Νέα απάντηση',
              },
            ]),
          ),
        ),
      );
      LanFrame frame() => tester.widget<LanFrame>(find.byType(LanFrame));

      frame().actions['Έτοιμοι']!();
      await tester.pump();
      frame().actions['Έναρξη']!();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(frame().phase, 'read');
      expect(frame().seconds, isNull);
      expect(frame().prompt, isNull);
      expect(frame().secret, isNull);
      expect(frame().judgeSecret, contains('Αθήνα'));
      expect(frame().judgeSecret, contains('Αθήναι'));
      expect(find.textContaining('Αθήναι'), findsNothing);

      frame().judgeActions['Χρόνος 10″']!();
      await tester.pump();
      expect(frame().seconds, 10);
      expect(frame().secret, 'Ποια είναι η πρωτεύουσα της Ελλάδας;');
      expect(frame().prompt, isNull);
      expect(frame().judgeSecret, contains('Αθήνα'));

      frame().actions['Απάντηση']!();
      await tester.pump();
      expect(find.textContaining('Αθήναι'), findsOneWidget);
      expect(frame().prompt, isNull);
      expect(frame().judgeSecret, contains('Αθήναι'));
      frame().judgeActions['Σωστό']!();
      await tester.pump();
      expect(frame().scores, [0, 0]);
      frame().judgeActions['Κλείδωμα']!();
      await tester.pump();
      expect(frame().phase, 'read');
      expect(frame().judgeSecret, contains('Νέα απάντηση'));
      expect(frame().secret, isNull);
      expect(frame().scores, [1, 0]);
      expect(frame().judgeSecret, isNot(contains('Αθήναι')));
    },
  );
}
