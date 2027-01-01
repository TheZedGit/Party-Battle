import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/actions.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/main.dart';
import 'package:party_battle/quiz.dart';
import 'package:party_battle/words.dart';

import '../actions_test.dart' as actions;
import '../words_test.dart' as words;

class _BuzzerFixture extends words.Fixture {
  _BuzzerFixture(super.game, super.cards);

  @override
  Map<String, dynamic> get resume => {
    'index': 12,
    'scores': [0, 0],
    'streak': 0,
    'rapidPoints': 0,
  };
}

LanFrame _frame(WidgetTester t) => t.widget(find.byType(LanFrame));

void _expectRouting(WidgetTester t, int? active, String? player, {int? judge}) {
  final frame = _frame(t);
  expect(frame.active, active, reason: 'Active team in ${frame.phase}');
  expect(frame.player, player, reason: 'Active player in ${frame.phase}');
  expect(frame.judge, judge, reason: 'Judge override in ${frame.phase}');
}

const _safeActionLabels = {
  'Βοήθεια · μία λέξη',
  'Έτοιμος',
  'Έτοιμοι',
  'Έναρξη',
  'Έτοιμη ομάδα · Ομάδα Α',
  'Έτοιμη ομάδα · Ομάδα Β',
  'Easy',
  'Medium',
  'Hard',
  'Σωστό', 'Λάθος', 'Πάσο', 'Παράβαση', 'Εγκατάλειψη', 'Αμφισβήτηση',
  'Έναρξη 10″', 'Έναρξη 30″', 'Τρεις σωστές', 'Χρόνος 10″',
  'Απάντηση', 'Υποβολή', 'Κλέψιμο', 'Δόθηκε απάντηση',
  'Αλλαγή απόφασης', 'Κλείδωμα', 'Κλείδωμα σκορ',
  // The Rank It fixture has two movable positions.
  'Πάνω • 2', 'Κάτω • 1',
};

void _expectProjection(
  WidgetTester t,
  String phase, {
  String? prompt,
  String? actorSecret,
  String? judgeSecret,
  List<String>? judgeWords,
  Map<String, dynamic>? board,
}) {
  final frame = _frame(t);
  expect(frame.phase, phase);
  expect(frame.prompt, prompt, reason: 'Public prompt in $phase');
  expect(frame.board?.toJson(), board, reason: 'Public board in $phase');
  expect(frame.secret, actorSecret, reason: 'Actor secret in $phase');
  expect(frame.judgeSecret, judgeSecret, reason: 'Judge secret in $phase');
  expect(frame.judgeWords, judgeWords, reason: 'Remote Judge words in $phase');
  final shortNames = const {
    'Wordplay',
    'Head Guess',
    'Charades',
    'Ten Seconds',
  }.contains(frame.game);
  expect(frame.teams, shortNames ? ['Άλφα', 'Βήτα'] : ['Ομάδα Α', 'Ομάδα Β']);
  expect(frame.player, isIn([null, 'Α1', 'Α2', 'Β1', 'Β2']));
  expect(frame.actions.keys, everyElement(isIn(_safeActionLabels)));
  expect(frame.judgeActions.keys, everyElement(isIn(_safeActionLabels)));
}

Future<void> _open(WidgetTester t, Widget game) =>
    t.pumpWidget(MaterialApp(home: Scaffold(body: game)));

Future<void> _countdown(WidgetTester t) async {
  await words.tap(t, 'Έναρξη');
  _expectProjection(t, 'countdown');
  await t.pump(const Duration(seconds: 3));
}

void main() {
  testWidgets('Wordplay only publishes the current card during play', (
    t,
  ) async {
    final deck = Deck.fromJson(
      File('content/el/wordplay.json').readAsStringSync(),
    );
    final game = MatchGame(
      deck,
      deck.categories.take(3).toSet(),
      'Standard',
      first: 0,
    );
    await _open(
      t,
      TableGame(
        game: game,
        teams: const ['Άλφα', 'Βήτα'],
        players: const [
          ['Α1', 'Α2'],
          ['Β1', 'Β2'],
        ],
        onExit: () {},
      ),
    );
    _expectProjection(t, 'handoff');
    _expectRouting(t, 0, 'Α1');
    await words.tap(t, 'Έτοιμος');
    await _countdown(t);

    void checkCard(WordCard card) {
      _expectRouting(t, 0, 'Α1');
      final secret = [
        card.target,
        if (card.sense != null) card.sense!,
        'Μην πεις • ${card.forbidden.join(' • ')}',
      ].join('\n');
      _expectProjection(
        t,
        'playing',
        actorSecret: secret,
        judgeSecret: secret,
        judgeWords: [card.target, ...card.forbidden],
      );
    }

    final first = game.current!;
    checkCard(first);
    await words.tap(t, 'Σωστό');
    expect(game.current!.target, isNot(first.target));
    checkCard(game.current!);
    await t.pump(const Duration(seconds: 60));
    _expectProjection(t, 'review');
    await words.tap(t, 'Κλείδωμα σκορ');
    _expectProjection(t, 'handoff');
    _expectRouting(t, 1, 'Β1');
  });

  for (final game in ['Head Guess', 'Charades', 'Ten Seconds']) {
    testWidgets('$game publishes only the current stage and role data', (
      t,
    ) async {
      final session = actions.Fixture(game);
      await _open(t, ActionGame(session: session));
      _expectProjection(t, 'handoff');
      _expectRouting(t, 0, 'Α1');
      await words.tap(t, 'Έτοιμος');
      await _countdown(t);
      final card = session.cards.singleWhere(
        (c) => c['id'] == session.revealed.single,
      );
      _expectRouting(t, 0, 'Α1');
      switch (game) {
        case 'Head Guess':
          _expectProjection(
            t,
            'live',
            prompt: 'Τι είμαι; · ${card['kind']} · +2',
            judgeSecret: card['target'] as String,
            judgeWords: [
              card['target'] as String,
              ...(card['aliases'] as List).cast<String>(),
            ],
          );
          await t.pump(const Duration(seconds: 90));
        case 'Charades':
          final secret = [
            card['action'],
            if (card['modifier'] != null) card['modifier'],
            'Καθιστά • ${card['seatedAction']}',
          ].join('\n');
          _expectProjection(
            t,
            'live',
            actorSecret: secret,
            judgeSecret: secret,
            judgeWords: [],
          );
          await words.tap(t, 'Σωστό');
        case 'Ten Seconds':
          final prompt = card['prompt'] as String;
          _expectProjection(t, 'reading', judgeSecret: prompt);
          await words.tap(t, 'Έναρξη 10″');
          _expectRouting(t, 0, 'Α1');
          _expectProjection(
            t,
            'live',
            prompt: prompt,
            judgeSecret: card['validityRule'] as String?,
            judgeWords: (card['examples'] as List).cast<String>(),
          );
          await words.tap(t, 'Τρεις σωστές');
      }
      _expectProjection(t, 'review');
      _expectRouting(t, 0, 'Α1');
      await words.tap(t, 'Κλείδωμα σκορ');
      _expectProjection(t, 'handoff');
      _expectRouting(t, 1, 'Β1');
    });
  }

  for (final buzzer in [false, true]) {
    final game = buzzer ? 'Fastest Finger' : 'Rapid Quiz';
    testWidgets('$game restricts the answer and aliases by phase', (t) async {
      final cards = List.generate(
        4,
        (i) => {
          'id': 'quiz-$i',
          'level': buzzer || i > 0 ? 'Medium' : 'Easy',
          'prompt': 'Ερώτηση $i',
          'answer': 'Απάντηση $i',
          'aliases': ['Συνώνυμο $i'],
        },
      );
      final session = buzzer
          ? _BuzzerFixture('Rapid Quiz', cards)
          : words.Fixture('Rapid Quiz', cards);
      await _open(t, QuizGame(session: session));
      _expectProjection(t, 'handoff');
      if (buzzer) {
        for (final team in session.teams) {
          await words.tap(t, 'Έτοιμη ομάδα · $team');
        }
      } else {
        await words.tap(t, 'Έτοιμοι');
      }
      await _countdown(t);
      final card = session.exposed.single;
      final prompt = card['prompt'] as String;
      final answers = [
        card['answer'] as String,
        ...(card['aliases'] as List).cast<String>(),
      ];
      final judgeSecret = "$prompt\nΑπάντηση • ${answers.join(' / ')}";

      if (buzzer) {
        _expectProjection(t, 'buzz', prompt: prompt);
        _expectRouting(t, null, null, judge: 0);
        await words.tap(t, session.teams[1]);
        _expectRouting(t, 1, null, judge: 0);
        _expectProjection(t, 'answer', prompt: prompt);
      } else {
        _expectRouting(t, 0, 'Α1', judge: 1);
        _expectProjection(t, 'read', judgeSecret: judgeSecret);
        await words.tap(t, 'Χρόνος 10″');
        _expectRouting(t, 0, 'Α1', judge: 1);
        _expectProjection(
          t,
          'answer',
          actorSecret: prompt,
          judgeSecret: judgeSecret,
          judgeWords: answers,
        );
      }
      await words.tap(t, 'Απάντησαν');
      _expectRouting(
        t,
        buzzer ? 1 : 0,
        buzzer ? null : 'Α1',
        judge: buzzer ? 0 : 1,
      );
      _expectProjection(
        t,
        'judge',
        prompt: buzzer ? prompt : null,
        judgeSecret: judgeSecret,
      );
      await words.tap(t, 'Σωστό');
      _expectRouting(
        t,
        buzzer ? 1 : 0,
        buzzer ? null : 'Α1',
        judge: buzzer ? 0 : 1,
      );
      _expectProjection(
        t,
        'review',
        prompt: buzzer ? prompt : null,
        judgeSecret: judgeSecret,
      );
      await words.tap(t, 'Κλείδωμα');
      if (buzzer) {
        _expectProjection(t, 'handoff');
      } else {
        final next = session.exposed.last;
        expect(next['id'], isNot(card['id']));
        _expectProjection(
          t,
          'read',
          judgeSecret:
              "${next['prompt']}\nΑπάντηση • ${next['answer']} / ${next['aliases'].single}",
        );
      }
    });
  }

  testWidgets('Rank It publishes shuffled labels before private solution', (
    t,
  ) async {
    final cards = List.generate(
      4,
      (i) => {
        'id': 'rank-$i',
        'level': 'Easy',
        'criterion': 'Σειρά $i',
        'unit': 'μονάδες',
        'items': [
          {'label': 'πρώτο $i', 'value': 91},
          {'label': 'δεύτερο $i', 'value': 812},
        ],
      },
    );
    final session = words.Fixture('Rank It', cards);
    await _open(t, QuizGame(session: session));
    _expectProjection(t, 'handoff');
    await words.tap(t, 'Έτοιμοι');
    await _countdown(t);
    final card = session.exposed.single;
    final items = (card['items'] as List).cast<Map<String, dynamic>>();
    final criterion = card['criterion'];
    _expectRouting(t, 0, 'Α1', judge: 1);
    _expectProjection(
      t,
      'answer',
      board: {
        'title': criterion,
        'top': 'Πρώτο',
        'bottom': 'Τελευταίο',
        'items': [
          {'label': items[1]['label']},
          {'label': items[0]['label']},
        ],
      },
    );
    await words.tap(t, 'Υποβολή');
    _expectRouting(t, 0, 'Α1', judge: 1);
    _expectProjection(
      t,
      'review',
      board: {
        'title': criterion,
        'top': 'Πρώτο',
        'bottom': 'Τελευταίο',
        'items': [
          for (final item in items)
            {
              'label': item['label'],
              'value': '${item['value']} μονάδες',
              'right': false,
            },
        ],
      },
    );
    await words.tap(t, 'Κλείδωμα');
    _expectProjection(t, 'handoff');
  });

  testWidgets('Word Rush keeps its Judge examples on the host', (t) async {
    final session = words.Fixture(
      'Word Rush',
      List.generate(
        40,
        (i) => {
          'id': 'rush-$i',
          'prompt': 'Πρόκληση $i',
          'validityRule': 'Κανόνας $i',
          'examples': ['καρέκλα $i'],
        },
      ),
    );
    await _open(t, WordsGame(session: session));
    _expectProjection(t, 'ready');
    await words.readyRush(t, session.teams);
    await _countdown(t);
    for (var i = 0; i < 10; i++) {
      _expectRouting(t, i % 2, i.isEven ? 'Α1' : 'Β1');
      final card = session.exposed.last;
      const limit = 'Τουλάχιστον 5 γράμματα';
      _expectProjection(
        t,
        'live',
        prompt: card['prompt'] as String,
        actorSecret: limit,
        judgeSecret: "$limit\n${card['validityRule']}",
      );
      await words.tap(t, i == 0 ? 'Σωστό' : 'Πάσο');
    }
    _expectProjection(
      t,
      'review',
      prompt: session.exposed.single['prompt'] as String,
    );
    _expectRouting(t, 0, 'Α1');
    await words.tap(t, 'Κλείδωμα σκορ');
    _expectProjection(t, 'ready');
  });

  testWidgets(
    'Popular Answer publishes only submitted matches across a steal',
    (t) async {
      final session = words.Fixture(
        'Popular Answer',
        List.generate(4, (i) => words.survey()..['id'] = 'survey-$i'),
      );
      await _open(t, WordsGame(session: session));
      _expectProjection(t, 'ready');
      await _countdown(t);
      // Closed places say only that they exist.
      Map<String, dynamic> board(Map<int, String> open, {bool all = false}) => {
        'title': 'Δοκιμή',
        'top': '',
        'bottom': '',
        'items': [
          for (var i = 0; i < 5; i++)
            {
              'label': open[i] ?? (all ? 'Λέξη $i' : '• • •'),
              if (open.containsKey(i) || all)
                'value': const ['31 %', '23 %', '17 %', '14 %', '9 %'][i],
              if (open.containsKey(i) || all) 'right': open.containsKey(i),
            },
        ],
      };
      _expectProjection(t, 'live', board: board({}));
      _expectRouting(t, 0, 'Α1');

      Future<void> answer(String text) async {
        await words.tap(t, 'Δόθηκε απάντηση');
        await t.enterText(find.byType(TextField), text);
        await words.tap(t, 'Έλεγχος');
      }

      await answer('Όρος 0');
      _expectRouting(t, 0, 'Α1');
      _expectProjection(
        t,
        'live',
        board: board({0: 'Λέξη 0'}),
        judgeSecret: 'Σωστό! Θέση 1 · Λέξη 0 · +5',
      );
      await answer('Λέξη 0');
      _expectRouting(t, 1, 'Β1');
      _expectProjection(
        t,
        'steal',
        board: board({0: 'Λέξη 0'}),
        judgeSecret: 'Έχει ήδη ανοίξει.',
      );

      await words.tap(t, 'Κλέψιμο');
      await answer('Όρος 1');
      _expectRouting(t, 1, 'Β1');
      _expectProjection(
        t,
        'review',
        board: board({0: 'Λέξη 0', 1: 'Λέξη 1'}, all: true),
        judgeSecret: 'Σωστό! Θέση 2 · Λέξη 1 · +4',
      );
      await words.tap(t, 'Κλείδωμα σκορ');
      _expectProjection(t, 'ready');
    },
  );
}
