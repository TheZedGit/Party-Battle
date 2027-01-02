import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/session.dart';
import 'package:party_battle/words.dart';

Map<String, dynamic> survey([
  List<int> counts = const [31, 23, 17, 14, 9, 6],
]) => {
  'question': 'Δοκιμή',
  'population': 'Τεχνητό δείγμα',
  'date': '2025-02-01',
  'sampleSize': 100,
  'onePerPerson': true,
  'verified': true,
  'evidence': 'fixture',
  'rows': [
    for (int i = 0; i < counts.length; i++)
      {
        'count': counts[i],
        'label': 'Λέξη $i',
        'aliases': ['Όρος $i'],
      },
  ],
};

class Fixture extends Fake implements Session {
  Fixture(this.game, this.cards);
  @override
  final String game;
  @override
  final List<Map<String, dynamic>> cards;
  @override
  final profile = 'Standard';
  @override
  final teams = ['Ομάδα Α', 'Ομάδα Β'];
  @override
  final players = [
    ['Α1', 'Α2'],
    ['Β1', 'Β2'],
  ];
  @override
  final first = 0;
  final exposed = <Map<String, dynamic>>[];
  List<int>? result;
  @override
  void Function(List<int>) get finish => (scores) {
    result = scores;
  };
  @override
  RowData? get resume => null;
  @override
  void Function(RowData)? get checkpoint => null;
  @override
  void Function(RowData) get seen => exposed.add;
}

Future<void> tap(WidgetTester t, String label) async {
  final finder = find.text(label);
  await t.ensureVisible(finder);
  await t.tap(finder);
  await t.pump();
}

Future<void> readyRush(WidgetTester t, List<String> teams) async {
  expect(
    t
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Έναρξη'))
        .onPressed,
    isNull,
  );
  for (final team in teams) {
    await tap(t, 'Έτοιμη ομάδα · $team');
  }
}

void main() {
  test('Open-ended flight frequency accepts a count inside the survey bin', () {
    final row = {
      'label': 'Πάνω από πέντε φορές',
      'aliases': ['6+'],
    };
    for (final answer in ['6', '6 φορές', 'έξι', 'επτά φορές', '12', '6+']) {
      expect(matchesSurveyAnswer(row, answer), isTrue, reason: answer);
    }
    for (final answer in ['5', 'πέντε φορές', '6η', '6.5', '']) {
      expect(matchesSurveyAnswer(row, answer), isFalse, reason: answer);
    }
  });

  test('survey rejects ties, malformed and unverified frequency tables', () {
    expect(eligibleSurvey(survey(), 'Standard'), isTrue);
    expect(eligibleSurvey(survey(), 'Casual'), isFalse);
    expect(eligibleSurvey(survey([40, 20, 16, 12, 8, 4]), 'Casual'), isTrue);
    expect(eligibleSurvey(survey([25, 23, 19, 15, 12, 6]), 'Standard'), isTrue);
    expect(
      eligibleSurvey(survey([24, 21, 19, 17, 11, 8]), 'Competitive'),
      isTrue,
    );
    for (final m in [
      survey([31, 23, 17, 13, 8, 8]),
      survey([31, 23, 17, 14, 9, 5]),
      survey()..['verified'] = false,
      survey()..['onePerPerson'] = false,
      survey()..['sampleSize'] = 99,
      survey()..['rows'] = null,
      survey()..['date'] = '2025-02-31',
      survey()..['evidence'] = '',
    ]) {
      expect(eligibleSurvey(m, 'Standard'), isFalse);
    }
  });
  Map<String, dynamic> rated(List<int> counts) => survey(counts)
    ..['onePerPerson'] = false
    ..['measure'] = 'Βαθμός 4 ή 5 στα 5';

  test('ratings may pass the sample and take the level from the top five', () {
    expect(eligibleSurvey(rated([90, 80, 70, 60, 50]), 'Casual'), isTrue);
    expect(eligibleSurvey(rated([60, 50, 40, 30, 20, 99]), 'Casual'), isFalse);
    final half = [80, 70, 60, 50, 40, 39, 39, 39, 39, 39, 39];
    expect(eligibleSurvey(rated(half), 'Standard'), isTrue);
    final wide = [90, 89, 88, 87, 86, 85, 85, 85, 85, 85, 85];
    expect(eligibleSurvey(rated(wide), 'Competitive'), isTrue);
    for (final m in [
      rated([101, 80, 70, 60, 50]),
      rated([90, 80, 80, 60, 50]),
      rated([90, 80, 70, 60, 50])..remove('measure'),
      rated([90, 80, 70, 60, 50])..['onePerPerson'] = null,
    ]) {
      expect(eligibleSurvey(m, 'Casual'), isFalse);
    }
  });

  test('a survey answer counts with or without its article', () {
    final row = {
      'label': 'Φίδια',
      'aliases': ['ο όφις'],
    };
    for (final answer in ['τα φίδια', 'Τα  Φίδια', 'φίδια', 'όφις']) {
      expect(matchesSurveyAnswer(row, answer), isTrue, reason: answer);
    }
    for (final answer in ['τα', 'τα ποντίκια', 'ταφίδια']) {
      expect(matchesSurveyAnswer(row, answer), isFalse, reason: answer);
    }
  });

  testWidgets('a rated board names its measure and its author', (t) async {
    final cards = [
      for (var i = 0; i < 4; i++)
        rated([40, 35, 30, 25, 20, 19, 19, 18, 17, 16, 16, 15])..addAll({
          'id': 'rated-$i',
          'source': 'Έρευνα Α',
          'author': 'Δημιουργός Α',
        }),
    ];
    expect(eligibleSurvey(cards.first, 'Standard'), isTrue);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordsGame(session: Fixture('Popular Answer', cards)),
        ),
      ),
    );
    expect(
      find.text('Τεχνητό δείγμα · Δείγμα: 100 · Βαθμός 4 ή 5 στα 5'),
      findsOneWidget,
    );
    await tap(t, 'Έναρξη');
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 20));
    await tap(t, 'Κλέψιμο');
    await t.pump(const Duration(seconds: 20));
    expect(
      find.text('Πηγή: Δημιουργός Α · Έρευνα Α · 2025-02-01'),
      findsOneWidget,
    );
    expect(find.text('40 %'), findsOneWidget);
  });

  testWidgets(
    'Word Rush rotates four duels, ignores extra taps and times out',
    (t) async {
      final raw = jsonDecode(File('content/el/rush.json').readAsStringSync());
      final s = Fixture(
        'Word Rush',
        List<Map<String, dynamic>>.from(raw['cards']),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WordsGame(session: s)),
        ),
      );
      expect(s.exposed, isEmpty);
      for (int duel = 0; duel < 4; duel++) {
        await readyRush(t, s.teams);
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        expect(find.text(s.cards[duel]['prompt']), findsOneWidget);
        expect(find.text('Τουλάχιστον 5 γράμματα'), findsOneWidget);
        await t.tap(find.text('Σωστό'));
        await t.tap(find.text('Σωστό'));
        await t.pump();
        await t.pump(const Duration(seconds: 5));
        expect(find.text('25″'), findsOneWidget);
        expect(find.textContaining('2/10'), findsOneWidget);
        await t.pump(const Duration(seconds: 25));
        for (int k = 0; k < 8; k++) {
          await tap(t, 'Πάσο');
        }
        await tap(t, 'Κλείδωμα σκορ');
      }
      expect(s.exposed.length, 4);
      expect(s.result, [2, 2]);
    },
  );
  testWidgets(
    'Word Rush requires both captains again after changing a verdict',
    (t) async {
      final raw = jsonDecode(File('content/el/rush.json').readAsStringSync());
      final s = Fixture(
        'Word Rush',
        List<Map<String, dynamic>>.from(raw['cards']),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WordsGame(session: s)),
        ),
      );
      final lock = find.widgetWithText(FilledButton, 'Κλείδωμα σκορ');
      for (int duel = 0; duel < 4; duel++) {
        await readyRush(t, s.teams);
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        for (int word = 0; word < 10; word++) {
          await tap(t, duel == 0 && word < 2 ? 'Αμφισβήτηση' : 'Πάσο');
        }
        if (duel == 0) {
          await tap(t, '1. Α1 · Αμφισβήτηση');
          for (final team in s.teams) {
            expect(t.widget<FilledButton>(lock).onPressed, isNull);
            await tap(t, team);
          }
          expect(t.widget<FilledButton>(lock).onPressed, isNotNull);

          await tap(t, '2. Β1 · Αμφισβήτηση');
          for (final team in s.teams.reversed) {
            final approval = find.widgetWithText(CheckboxListTile, team);
            expect(t.widget<CheckboxListTile>(approval).value, isFalse);
            expect(t.widget<FilledButton>(lock).onPressed, isNull);
            await tap(t, team);
          }
          expect(t.widget<FilledButton>(lock).onPressed, isNotNull);
        }
        await tap(t, 'Κλείδωμα σκορ');
      }
      expect(s.result, [1, 1]);
    },
  );
  testWidgets(
    'A Word Rush timeout overturned by captains needs the heard word',
    (t) async {
      final raw = jsonDecode(File('content/el/rush.json').readAsStringSync());
      final s = Fixture(
        'Word Rush',
        List<Map<String, dynamic>>.from(raw['cards']),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WordsGame(session: s)),
        ),
      );
      await readyRush(t, s.teams);
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 30));
      for (int i = 1; i < 10; i++) {
        await tap(t, 'Πάσο');
      }
      await tap(t, '1. Α1 · Λήξη');
      for (final team in s.teams) {
        await tap(t, team);
      }
      final lock = find.widgetWithText(FilledButton, 'Κλείδωμα σκορ');
      expect(t.widget<FilledButton>(lock).onPressed, isNull);
      await t.enterText(find.byType(TextFormField), 'καρέκλα');
      await t.pump();
      expect(t.widget<FilledButton>(lock).onPressed, isNull);
      for (final team in s.teams) {
        await tap(t, team);
      }
      await tap(t, 'Κλείδωμα σκορ');
      expect(find.textContaining('Ομάδα Α  ·  1'), findsOneWidget);
    },
  );

  testWidgets(
    'Popular Answer hides solutions, handles aliases, repeats and one steal',
    (t) async {
      final s = Fixture(
        'Popular Answer',
        List.generate(4, (i) => survey()..['id'] = 'test-$i'),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WordsGame(session: s)),
        ),
      );
      Future<void> answer(String value) async {
        await tap(t, 'Δόθηκε απάντηση');
        await t.enterText(find.byType(TextField), value);
        await tap(t, 'Έλεγχος');
      }

      for (int i = 0; i < 4; i++) {
        await tap(t, 'Έναρξη');
        await t.pump(const Duration(seconds: 3));
        expect(find.textContaining('fixture'), findsNothing);
        expect(find.textContaining('Λέξη 0'), findsNothing);
        expect(find.text('20″'), findsOneWidget);
        await t.pump(const Duration(seconds: 11));
        expect(find.text('9″'), findsOneWidget);
        await answer(' ΟΡΟΣ  0 ');
        expect(find.text('Λέξη 0'), findsOneWidget);
        expect(find.text('31 %'), findsOneWidget);
        expect(find.textContaining('Λέξη 1'), findsNothing);
        await answer('λέξη 0');
        await tap(t, 'Κλέψιμο');
        await answer('Λέξη 1');
        expect(find.textContaining('fixture'), findsOneWidget);
        expect(find.textContaining('Λέξη 4'), findsOneWidget);
        await tap(t, 'Κλείδωμα σκορ');
      }
      expect(s.result, [18, 18]);
    },
  );
  testWidgets(
    'Popular Answer captains approve a correction for a submitted answer',
    (t) async {
      final s = Fixture(
        'Popular Answer',
        List.generate(4, (i) => survey()..['id'] = 'test-$i'),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WordsGame(session: s)),
        ),
      );
      await tap(t, 'Έναρξη');
      await t.pump(const Duration(seconds: 3));
      await tap(t, 'Δόθηκε απάντηση');
      await t.enterText(find.byType(TextField), 'Όροος 0');
      await tap(t, 'Έλεγχος');
      await tap(t, 'Κλέψιμο');
      await t.pump(const Duration(seconds: 20));
      await tap(t, 'Χωρίς πόντους');
      await t.pumpAndSettle();
      await tap(t, 'Θέση 1 · Λέξη 0');
      await t.pumpAndSettle();
      final lock = find.widgetWithText(FilledButton, 'Κλείδωμα σκορ');
      expect(t.widget<FilledButton>(lock).onPressed, isNull);
      await tap(t, s.teams.first);
      expect(t.widget<FilledButton>(lock).onPressed, isNull);
      await tap(t, s.teams.last);
      await tap(t, 'Κλείδωμα σκορ');
      expect(find.text('${s.teams.first}  ·  5  (+0)'), findsOneWidget);
    },
  );
}
