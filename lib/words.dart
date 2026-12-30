import 'package:material_ui/material_ui.dart';
import 'hub.dart' show SessionTable;
import 'judge.dart';
import 'lan/bridge.dart';
import 'round_rules.dart';
import 'round_ui.dart';
import 'session.dart';
import 'settings.dart';
import 'tournament.dart';

String _key(String s) {
  const accented = 'άέήίϊΐόύϋΰώς';
  const plain = 'αεηιιιουυυωσ';
  return s
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\u0301\u0308]'), '')
      .replaceAllMapped(
        RegExp('[$accented]'),
        (m) => plain[accented.indexOf(m[0]!)],
      );
}

bool eligibleSurvey(RowData card, String profile) {
  final rows = card['rows'], n = card['sampleSize'];
  if (rows is! List ||
      rows.length < 5 ||
      n is! int ||
      n < 100 ||
      card['onePerPerson'] != true ||
      card['verified'] != true)
    return false;
  for (final field in ['question', 'population', 'date', 'evidence']) {
    final value = card[field];
    if (value is! String || value.trim().isEmpty) return false;
  }
  final date = DateTime.tryParse(card['date']);
  if (date == null || date.toIso8601String().split('T').first != card['date'])
    return false;
  final names = <String>{};
  int total = 0, previous = n;
  for (int i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row is! Map || row['aliases'] is! List) return false;
    final count = row['count'];
    if (count is! int ||
        count <= 0 ||
        count > previous ||
        (i > 0 && i <= 5 && count == previous))
      return false;
    final variants = <String>{};
    for (final v in [row['label'], ...row['aliases'] as List]) {
      if (v is! String || _key(v).isEmpty || names.contains(_key(v)))
        return false;
      variants.add(_key(v));
    }
    names.addAll(variants);
    previous = count;
    total += count;
  }
  final first = rows.first['count'] as int;
  return total == n &&
      profile ==
          (100 * first >= 40 * n
              ? 'Casual'
              : 100 * first >= 25 * n
              ? 'Standard'
              : 'Competitive');
}

class WordsGame extends StatefulWidget {
  const WordsGame({super.key, required this.session});
  final Session session;
  @override
  State<WordsGame> createState() => _WordsGameState();
}

enum _Phase { ready, countdown, live, type, steal, review, done }

class _WordsGameState extends State<WordsGame> with RoundClock<WordsGame> {
  Session get s => widget.session;
  bool get rush => s.game == 'Word Rush';
  final scores = [0, 0];
  int round = 0;
  _Phase phase = _Phase.ready;
  int firstRound = 0;
  final lockedSurveyIds = <String>{};
  late final List<RowData> attemptCards;
  RowData get card => attemptCards[round - firstRound];
  int get lead => attemptLead(s.game, s.first, round);
  int get active =>
      (lead +
          (rush
              ? marks.length
              : stealing
              ? 1
              : 0)) %
      2;
  String player(int team) =>
      s.players[team][(rush ? round : round ~/ 2) % s.players[team].length];
  final marks = <String>[];
  final previousWords = <String>{};
  String? heardWord;
  final awarded = <bool>[];
  final approvals = <int>{};
  final revealed = <int, int>{};
  final input = TextEditingController();
  final powerStart = GlobalKey<PowerStartState>();
  bool stealing = false;
  String feedback = '';
  bool get edited =>
      marks.asMap().entries.any((e) => (e.value == 'Σωστό') != awarded[e.key]);
  List<dynamic> get rows => card['rows'];
  String get limit => switch (s.profile) {
    'Standard' => 'Τουλάχιστον 5 γράμματα',
    'Competitive' => 'Τουλάχιστον 7 γράμματα',
    _ => 'Χωρίς όριο μήκους',
  };
  @override
  void initState() {
    super.initState();
    final resume = s.resume;
    if (resume != null) {
      firstRound = round = resume['round'] as int;
      scores.setAll(0, List<int>.from(resume['scores'] as List));
      if (!rush)
        lockedSurveyIds.addAll(List<String>.from(resume['lockedSurveyIds']));
    }
    attemptCards = rush
        ? s.cards
        : s.cards
              .where((card) => !lockedSurveyIds.contains(card['id']))
              .toList();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void checkpoint() {
    s.checkpoint?.call({
      'round': round,
      'scores': List.of(scores),
      if (!rush) 'lockedSurveyIds': lockedSurveyIds.toList(),
    });
  }

  void accept(VoidCallback update) {
    setState(update);
    checkpoint();
  }

  void start() {
    if (phase != _Phase.ready) return;
    phase = _Phase.countdown;
    startClock(3, () {
      s.seen(card);
      nextAnswer();
    });
    checkpoint();
  }

  void nextAnswer() {
    phase = _Phase.live;
    startClock(rush ? 5 : 10, () {
      if (rush) {
        mark('Λήξη');
      } else {
        playCue(context, GameCue.timeout);
        miss('Έληξε ο χρόνος.');
      }
    }, warn: true);
    checkpoint();
  }

  void mark(String result) {
    stopClock();
    if (heardWord case final word?) previousWords.add(word);
    heardWord = null;
    marks.add(result);
    awarded.add(result == 'Σωστό');
    final cue = switch (result) {
      'Σωστό' => GameCue.correct,
      'Λάθος' => GameCue.wrong,
      'Λήξη' => GameCue.timeout,
      _ => null,
    };
    if (cue != null) playCue(context, cue);
    if (marks.length == 10) {
      accept(() => phase = _Phase.review);
    } else {
      nextAnswer();
    }
  }

  void miss(String reason) {
    feedback = reason;
    accept(() => phase = stealing ? _Phase.review : _Phase.steal);
  }

  void openInput([String? candidate]) {
    if (phase != _Phase.live) return;
    if (candidate != null) input.text = candidate;
    stopClock();
    accept(() => phase = _Phase.type);
  }

  void startSteal() {
    if (phase != _Phase.steal) return;
    stealing = true;
    feedback = '';
    nextAnswer();
  }

  void checkAnswer() {
    if (phase != _Phase.type) return;
    final answer = _key(input.text);
    input.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    for (int i = 0; i < 5; i++) {
      final row = rows[i];
      final names = <String>[
        row['label'],
        ...List<String>.from(row['aliases']),
      ];
      if (!names.any((label) => _key(label) == answer)) continue;
      if (revealed.containsKey(i)) {
        playCue(context, GameCue.wrong);
        miss('Έχει ήδη ανοίξει.');
        return;
      }
      revealed[i] = active;
      playCue(context, GameCue.correct);
      feedback = 'Σωστό! +${5 - i}';
      if (stealing || revealed.length == 5) {
        accept(() => phase = _Phase.review);
      } else {
        nextAnswer();
      }
      return;
    }
    playCue(context, GameCue.wrong);
    miss('Εκτός πεντάδας.');
  }

  int points(int team) {
    if (rush) {
      return awarded
          .asMap()
          .entries
          .where((e) => e.value && (lead + e.key) % 2 == team)
          .length;
    }
    return revealed.entries
        .where((e) => e.value == team)
        .fold<int>(0, (sum, e) => sum + 5 - e.key);
  }

  void lock() {
    if (phase != _Phase.review || (edited && approvals.length < 2)) return;
    final tournament = TournamentScope.maybeOf(context);
    for (int i = 0; i < 2; i++) {
      final earned = points(i);
      final bonus = sharedAttempt(s.game, round) || i == lead
          ? tournament?.settle(round, i, earned) ?? 0
          : 0;
      scores[i] += earned + bonus;
    }
    if (round + 1 == attemptCount(s.game)) {
      setState(() => phase = _Phase.done);
      s.finish(List.of(scores));
      return;
    }
    accept(() {
      if (!rush) lockedSurveyIds.add(card['id'] as String);
      round++;
      phase = _Phase.ready;
      approvals.clear();
      marks.clear();
      previousWords.clear();
      heardWord = null;
      awarded.clear();
      revealed.clear();
      feedback = '';
      stealing = false;
    });
  }

  Widget heading(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: Theme.of(
      context,
    ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
  );
  Widget note(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 16),
  );
  Widget primary(String label, VoidCallback? onTap) =>
      FilledButton(onPressed: onTap, child: Text(label));
  Widget scoreBar() => Row(
    children: [
      for (int team = 0; team < 2; team++)
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: note(
                '${s.teams[team]}  ·  ${scores[team]}  (+${points(team)})',
              ),
            ),
          ),
        ),
    ],
  );
  List<Widget> rushButtons() {
    final index = marks.length;
    void choose(String result) {
      if (phase == _Phase.live && index == marks.length) mark(result);
    }

    return [
      primary('Σωστό', () => choose('Σωστό')),
      Row(
        children: [
          for (final label in ['Λάθος', 'Πάσο'])
            Expanded(
              child: OutlinedButton(
                onPressed: () => choose(label),
                child: Text(label),
              ),
            ),
        ],
      ),
      TextButton(
        onPressed: () => choose('Αμφισβήτηση'),
        child: const Text('Αμφισβήτηση'),
      ),
    ];
  }

  List<Widget> surveyBoard() => [
    for (int i = 0; i < 5; i++)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Text(' ${i + 1}   '),
              Expanded(
                child: Text(
                  revealed.containsKey(i) || phase == _Phase.review
                      ? "${rows[i]['label']}  ·  ${rows[i]['count']}"
                      : '••••••',
                ),
              ),
              Text('+${5 - i} '),
            ],
          ),
        ),
      ),
    if (feedback.isNotEmpty) note(feedback),
  ];

  Widget surveySample() =>
      note("${card['population']} · Δείγμα: ${card['sampleSize']}");

  Widget surveySource() {
    final title = card['source'];
    final citation = title is String && title.trim().isNotEmpty
        ? "FiveThirtyEight · $title · ${card['date']}"
        : card['evidence'];
    return SelectableText('Πηγή: $citation');
  }

  List<Widget> review() => [
    heading('Ανασκόπηση'),
    if (rush) ...[
      note('Ελέγξτε τις αμφισβητήσεις. Μετρά μόνο η πρώτη έγκυρη εμφάνιση.'),
      for (int i = 0; i < marks.length; i++)
        CheckboxListTile(
          title: Text('${i + 1}. ${player((lead + i) % 2)} · ${marks[i]}'),
          value: awarded[i],
          onChanged: (v) => accept(() {
            awarded[i] = v!;
            approvals.clear();
          }),
        ),
      if (edited) ...[
        note('Οι αρχηγοί εγκρίνουν τη διόρθωση'),
        for (int i = 0; i < 2; i++)
          CheckboxListTile(
            title: Text(s.teams[i]),
            value: approvals.contains(i),
            onChanged: (v) => accept(() {
              if (v!) {
                approvals.add(i);
              } else {
                approvals.remove(i);
              }
            }),
          ),
      ],
    ] else ...[
      heading(card['question']),
      surveySample(),
      ...surveyBoard(),
      surveySource(),
    ],
    scoreBar(),
    primary('Κλείδωμα σκορ', edited && approvals.length < 2 ? null : lock),
  ];
  List<Widget> body() {
    switch (phase) {
      case _Phase.ready:
        return [
          scoreBar(),
          heading(
            rush ? '${player(lead)}  •  ${player(1 - lead)}' : s.teams[lead],
          ),
          if (rush) ...[
            note(
              'Ξεκινά ο παίκτης ${player(lead)}. Πέντε λέξεις ο καθένας, εναλλάξ.',
            ),
            note(limit),
            note(card['validityRule']),
            note(
              'Μετρήστε γράμματα στο βασικό λήμμα χωρίς παύλες. Ο κριτής πατά αμέσως την απόφαση. Ο επόμενος έχει 5″.',
            ),
          ] else ...[
            note(
              'Απαντά ο παίκτης ${player(lead)}. Βρείτε τις πέντε δημοφιλέστερες απαντήσεις.',
            ),
            note(
              'Ο κριτής σταματά το 10″ μόλις ακούσει την απάντηση και μετά την καταχωρίζει. Στο πρώτο λάθος, η άλλη ομάδα έχει μία ευκαιρία.',
            ),
          ],
          PowerStart(
            key: powerStart,
            attempt: round,
            teams: rush ? const [0, 1] : [lead],
            onStart: start,
          ),
        ];
      case _Phase.countdown:
        return [RoundTimer(seconds: seconds, showSecondsMark: false)];
      case _Phase.live:
        return [
          LinearProgressIndicator(value: seconds / (rush ? 5 : 10)),
          Center(
            child: RoundGameBadge(
              game: s.game,
              tint: Color(rush ? 0xff66e5c2 : 0xffa6db76),
            ),
          ),
          heading(rush ? card['prompt'] : card['question']),
          if (rush) ...[
            note(limit),
            note('Λέξη ${marks.length + 1} / 10  ·  ${s.teams[active]}'),
            heading(player(active)),
          ] else ...[
            surveySample(),
            note('${s.teams[active]}  ·  ${player(active)}'),
            ...surveyBoard(),
          ],
        ];
      case _Phase.type:
        return [
          note(card['question']),
          surveySample(),
          TextField(
            controller: input,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Τελική απάντηση'),
            onSubmitted: (_) => checkAnswer(),
          ),
          primary('Έλεγχος', checkAnswer),
        ];
      case _Phase.steal:
        return [
          note(feedback),
          heading(s.teams[1 - lead]),
          note('Μία ευκαιρία σε 10″'),
          primary('Κλέψιμο', startSteal),
        ];
      case _Phase.review:
        return review();
      case _Phase.done:
        return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final rounds = attemptCount(s.game);
    if (attemptCards.length < (rush ? rounds : rounds - firstRound) ||
        (!rush &&
            !attemptCards
                .take(rounds - firstRound)
                .every((c) => eligibleSurvey(c, s.profile)))) {
      return Center(child: note('Δεν υπάρχουν τέσσερις κατάλληλες κάρτες.'));
    }
    final paused =
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) == false;
    final live = !paused && phase == _Phase.live;
    final steal = !paused && phase == _Phase.steal;
    final reviewing = !paused && phase == _Phase.review;
    final exposed =
        live || steal || reviewing || (!paused && phase == _Phase.type);
    final actor = switch (phase) {
      _Phase.done => null,
      _Phase.steal => 1 - lead,
      _ => active,
    };
    final word = marks.length;
    final duel = round;
    final judgePanel = live && lan.hostJudgeAllowed
        ? JudgePanel(
            game: s.game,
            card: '$round:$word:${revealed.length}:$stealing',
            words: rush
                ? [
                    switch (s.profile) {
                      'Standard' => '5',
                      'Competitive' => '7',
                      _ => '0',
                    },
                    ...?(card['examples'] as List?)?.cast<String>(),
                  ]
                : const [],
            seconds: seconds,
            previous: Set.of(previousWords),
            onWord: rush
                ? (candidate) {
                    if (round == duel &&
                        marks.length == word &&
                        phase == _Phase.live) {
                      heardWord = candidate;
                    }
                  }
                : null,
            onCandidate: rush ? null : openInput,
          )
        : null;
    return LanFrame(
      game: s.game,
      phase: phase.name,
      revision: (round, word, revealed.length, stealing, approvals.length),
      teams: s.teams,
      scores: scores,
      active: actor,
      player: actor == null ? null : player(actor),
      seconds: switch (phase) {
        _Phase.live || _Phase.countdown => seconds,
        _ => null,
      },
      prompt: exposed ? card[rush ? 'prompt' : 'question'] as String : null,
      secret: rush && live
          ? limit
          : !rush && exposed && revealed.isNotEmpty
          ? [
              for (int i = 0; i < rows.length; i++)
                if (revealed.containsKey(i)) "${i + 1}. ${rows[i]['label']}",
            ].join('\n')
          : null,
      judgeSecret: rush && live
          ? '$limit\n${card['validityRule']}'
          : !rush && exposed && feedback.isNotEmpty
          ? feedback
          : null,
      paused: paused,
      onDisconnect: () => SessionTable.pauseOf(context),
      actions: {
        if (!paused && phase == _Phase.ready)
          'Έναρξη': () => powerStart.currentState?.start(),
        if (steal) 'Κλέψιμο': startSteal,
      },
      judgeActions: {
        if (rush && live)
          for (final label in ['Σωστό', 'Λάθος', 'Πάσο', 'Αμφισβήτηση'])
            label: () {
              if (phase == _Phase.live && marks.length == word) mark(label);
            },
        if (!rush && live) 'Δόθηκε απάντηση': openInput,
        if (reviewing && (!edited || approvals.length == 2))
          'Κλείδωμα σκορ': lock,
      },
      child: buildBoard(judgePanel),
    );
  }

  Widget buildBoard(Widget? judgePanel) => phase == _Phase.live
      ? TimedBoard(
          timer: RoundTimer(seconds: seconds),
          content: [
            note("${rush ? 'Μονομαχία' : 'Πίνακας'} ${round + 1} / 4"),
            ...body(),
          ],
          actions: rush
              ? rushButtons()
              : [primary('Δόθηκε απάντηση', openInput)],
          judge: judgePanel,
        )
      : Center(
          child: SingleChildScrollView(
            key: ValueKey((round, phase)),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                note("${rush ? 'Μονομαχία' : 'Πίνακας'} ${round + 1} / 4"),
                for (final child in body())
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: child,
                  ),
                if (judgePanel != null) judgePanel,
              ],
            ),
          ),
        );
}
