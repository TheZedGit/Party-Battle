import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/judge.dart';

void main() {
  const channel = MethodChannel('party_battle/judge');
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Widget app(
    String game, {
    String card = 'first',
    List<String> words = const [],
    Set<String>? previous,
    ValueChanged<String>? onWord,
    ValueChanged<String>? onCandidate,
  }) => MaterialApp(
    home: Scaffold(
      body: JudgePanel(
        card: card,
        game: game,
        words: words,
        seconds: 10,
        previous: previous,
        onWord: onWord,
        onCandidate: onCandidate,
      ),
    ),
  );

  Future<String> start(WidgetTester tester) async {
    await tester.tap(find.text('Έναρξη μικροφώνου'));
    await tester.pump();
    return calls.lastWhere((call) => call.method == 'start').arguments['id']
        as String;
  }

  Future<void> textEvent(
    WidgetTester tester,
    String id,
    String text, {
    bool segment = false,
  }) async {
    final complete = Completer<void>();
    messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('text', {
          'id': id,
          'text': text,
          if (segment) 'segment': true,
        }),
      ),
      (_) => complete.complete(),
    );
    await complete.future;
    await tester.pump();
  }

  testWidgets('quiz gives a generic hint and drops stale events', (
    tester,
  ) async {
    final quiz = app('Rapid Quiz', words: ['42']);
    await tester.pumpWidget(quiz);
    final oldId = await start(tester);
    await textEvent(tester, oldId, 'είναι σαράντα δύο');
    expect(find.text('Αναγνωρίστηκε αποδεκτή απάντηση.'), findsNothing);
    await tester.pumpWidget(app('Rapid Quiz', card: 'second', words: ['42']));
    final id = await start(tester);
    await textEvent(tester, oldId, '42');
    expect(find.text('Αναγνωρίστηκε αποδεκτή απάντηση.'), findsNothing);
    await textEvent(tester, id, 'σαράντα δύο');
    expect(find.text('Αναγνωρίστηκε αποδεκτή απάντηση.'), findsOneWidget);
    expect(find.textContaining('42'), findsNothing);
    await textEvent(tester, id, 'σαράντα δύο ή τρία');
    expect(find.text('Αναγνωρίστηκε αποδεκτή απάντηση.'), findsNothing);
  });

  testWidgets('Head Guess matches aliases at word boundaries', (tester) async {
    await tester.pumpWidget(app('Head Guess', words: ['Αθήνα', 'Athens']));
    final id = await start(tester);
    await textEvent(tester, id, 'AthensX');
    expect(find.text('Αναγνωρίστηκε η λέξη.'), findsNothing);
    await textEvent(tester, id, 'Λέω Athens!');
    expect(find.text('Αναγνωρίστηκε η λέξη.'), findsOneWidget);
    await textEvent(tester, id, 'Λέω AthensX');
    expect(find.text('Αναγνωρίστηκε η λέξη.'), findsNothing);
  });

  testWidgets(
    'Ten Seconds replaces revised partials and deduplicates restarts',
    (tester) async {
      final game = app('Ten Seconds', words: ['μήλο', 'αχλάδι', 'λεμόνι']);
      await tester.pumpWidget(game);
      final id = await start(tester);
      await textEvent(tester, id, 'μήλο αχλάδι');
      expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
      await textEvent(tester, id, 'μήλο');
      expect(find.text('Γνωστά παραδείγματα: 1'), findsOneWidget);
      await tester.tap(find.text('Διακοπή μικροφώνου'));
      await tester.pump();
      final restarted = await start(tester);
      await textEvent(tester, restarted, 'μήλο λεμόνι μήλο');
      expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
      expect(find.textContaining('λεμόνι'), findsNothing);
      await tester.pumpWidget(
        app('Ten Seconds', card: 'next', words: ['μήλο']),
      );
      expect(find.text('Γνωστά παραδείγματα: 0'), findsOneWidget);
    },
  );

  testWidgets('Ten Seconds keeps distinct finalized segments', (tester) async {
    final game = app('Ten Seconds', words: ['μήλο', 'αχλάδι', 'λεμόνι']);
    await tester.pumpWidget(game);
    final id = await start(tester);
    await textEvent(tester, id, 'λεμόνι');
    await textEvent(tester, id, 'μήλο', segment: true);
    expect(find.text('Γνωστά παραδείγματα: 1'), findsOneWidget);
    await textEvent(tester, id, 'αχλάδι και μήλο', segment: true);
    expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
    await textEvent(tester, id, 'λεμόνι');
    expect(find.text('Γνωστά παραδείγματα: 3'), findsOneWidget);
    await textEvent(tester, id, 'μήλο');
    expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
    await tester.tap(find.text('Διακοπή μικροφώνου'));
    await tester.pump();
    final restarted = await start(tester);
    await textEvent(tester, id, 'λεμόνι', segment: true);
    expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
    await textEvent(tester, restarted, 'λεμόνι', segment: true);
    expect(find.text('Γνωστά παραδείγματα: 3'), findsOneWidget);
    await tester.pumpWidget(app('Ten Seconds', card: 'next'));
    expect(find.text('Γνωστά παραδείγματα: 0'), findsOneWidget);
  });

  testWidgets('Charades reports speech without displaying it', (tester) async {
    await tester.pumpWidget(app('Charades'));
    final id = await start(tester);
    await textEvent(tester, id, '  ');
    expect(find.text('Ανιχνεύτηκε ομιλία.'), findsNothing);
    await textEvent(tester, id, 'μυστική απάντηση');
    expect(find.text('Ανιχνεύτηκε ομιλία.'), findsOneWidget);
    expect(find.textContaining('μυστική'), findsNothing);
  });

  testWidgets('Ten Seconds counts separate mentions of nested examples', (
    tester,
  ) async {
    await tester.pumpWidget(
      app('Ten Seconds', words: ['τένις', 'τένις παραλίας']),
    );
    final id = await start(tester);
    await textEvent(tester, id, 'τένις παραλίας');
    expect(find.text('Γνωστά παραδείγματα: 1'), findsOneWidget);
    await textEvent(tester, id, 'τένις και τένις παραλίας');
    expect(find.text('Γνωστά παραδείγματα: 2'), findsOneWidget);
  });

  testWidgets(
    'Word Rush checks the latest normalized word locally',
    (tester) async {
      final words = <String>[];
      await tester.pumpWidget(
        app(
          'Word Rush',
          words: ['5', 'Μήλο', 'Αχλάδι'],
          previous: {'μηλο'},
          onWord: words.add,
        ),
      );
      final id = await start(tester);
      await textEvent(tester, id, 'θα πω μήλο');
      expect(words, ['μηλο']);
      expect(find.text('Ελάχιστο μήκος: 5 γράμματα'), findsOneWidget);
      expect(find.textContaining('Επανάληψη'), findsOneWidget);
      expect(find.textContaining('Μικρό μήκος'), findsOneWidget);
      await textEvent(tester, id, 'θα πω αχλάδι');
      expect(words, ['μηλο', 'αχλαδι']);
      expect(find.textContaining('Επανάληψη'), findsNothing);
      expect(find.textContaining('Γνωστό παράδειγμα'), findsOneWidget);
    },
  );

  testWidgets('Word Rush omits the length hint with no minimum', (
    tester,
  ) async {
    await tester.pumpWidget(app('Word Rush', words: ['0', 'Μήλο']));
    final id = await start(tester);
    await textEvent(tester, id, 'μήλο');
    expect(find.textContaining('Ελάχιστο μήκος'), findsNothing);
    expect(find.textContaining('Γνωστό παράδειγμα'), findsOneWidget);
  });

  testWidgets('Word Rush matches a compound across spelling variants', (
    tester,
  ) async {
    final words = <String>[];
    await tester.pumpWidget(
      app(
        'Word Rush',
        words: ['8', 'πινγκ-πονγκ'],
        previous: {'πινγκ πονγκ'},
        onWord: words.add,
      ),
    );
    final id = await start(tester);
    await textEvent(tester, id, 'λέω πινγκ-πονγκ');
    expect(words, ['πινγκ πονγκ']);
    expect(find.textContaining('Γνωστό παράδειγμα'), findsOneWidget);
    expect(find.textContaining('Επανάληψη'), findsOneWidget);
    expect(find.textContaining('Μικρό μήκος'), findsNothing);
    await textEvent(tester, id, 'λέω πινγκ πονγκ');
    expect(words, ['πινγκ πονγκ']);
    expect(find.textContaining('Γνωστό παράδειγμα'), findsOneWidget);
    await textEvent(tester, id, 'άσχετο πονγκ');
    expect(words, ['πινγκ πονγκ', 'πονγκ']);
    expect(find.textContaining('Γνωστό παράδειγμα'), findsNothing);
    expect(find.textContaining('Επανάληψη'), findsNothing);
    expect(find.textContaining('Μικρό μήκος'), findsOneWidget);
  });

  testWidgets('Popular Answer requires an explicit confirmation', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(app('Popular Answer', onCandidate: selected.add));
    final id = await start(tester);
    await textEvent(tester, id, ' Μια απάντηση ');
    expect(selected, isEmpty);
    expect(find.text('Μια απάντηση'), findsOneWidget);
    await tester.tap(find.text('Χρήση πρότασης'));
    await tester.pump();
    expect(selected, ['Μια απάντηση']);
    expect(find.text('Μια απάντηση'), findsNothing);
    await tester.pumpWidget(
      app('Popular Answer', card: 'next', onCandidate: selected.add),
    );
    await textEvent(tester, id, 'παλιό αποτέλεσμα');
    expect(find.text('παλιό αποτέλεσμα'), findsNothing);
    expect(selected, ['Μια απάντηση']);
  });
}
