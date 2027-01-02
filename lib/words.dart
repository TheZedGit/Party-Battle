import 'package:material_ui/material_ui.dart';
import 'hub.dart' show SessionTable;
import 'judge.dart';
import 'lan/board.dart';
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

String _bare(String key) => key.replaceFirst(_article, '');
final _article = RegExp(r'^(ο|η|το|οι|τα|τον|την|τη|τουσ|τισ|των) (?=.)');

bool matchesSurveyAnswer(RowData row, String input) {
  final answer = _key(input);
  final label = row['label'] as String;
  if ([
    label,
    ...(row['aliases'] as List).cast<String>(),
  ].any((v) => _bare(_key(v)) == _bare(answer))) {
    return true;
  }
  // The source uses an open-ended count. Accept a specific count in that bin.
  if (_key(label) != 'πανω απο πεντε φορεσ') return false;
  final count = answer.replaceFirst(RegExp(r' φορεσ$'), '');
  if (RegExp(r'^\d+$').hasMatch(count)) return (int.tryParse(count) ?? 0) >= 6;
  return const {
    'εξι',
    'επτα',
    'εφτα',
    'οκτω',
    'οχτω',
    'εννεα',
    'εννια',
    'δεκα',
  }.contains(count);
}

bool eligibleSurvey(RowData card, String profile) {
  final rows = card['rows'], n = card['sampleSize'];
  if (rows is! List ||
      rows.length < 5 ||
      n is! int ||
      n < 100 ||
      card['verified'] != true)
    return false;
  for (final field in ['question', 'population', 'date', 'evidence']) {
    final value = card[field];
    if (value is! String || value.trim().isEmpty) return false;
  }
  final date = DateTime.tryParse(card['date']);
  if (date == null || date.toIso8601String().split('T').first != card['date'])
    return false;
  // People either gave one answer or rated every option on its own.
  final rated = card['onePerPerson'] == false;
  final measure = card['measure'];
  if (rated
      ? measure is! String || measure.trim().isEmpty
      : card['onePerPerson'] != true)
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
  // One answer: how many gave the first. Ratings: how much the top five hold.
  final topFive = rows
      .take(5)
      .fold<int>(0, (sum, r) => sum + r['count'] as int);
  final (top, whole, casual, standard) = rated
      ? (topFive, total, 60, 50)
      : (rows.first['count'] as int, n, 40, 25);
  return (rated || total == n) &&
      profile ==
          (100 * top >= casual * whole
              ? 'Casual'
              : 100 * top >= standard * whole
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
  final disputeWords = <int, String>{};
  final readyTeams = <int>{};
  final unmatched = <({int team, String answer})>[];
  final corrections = <int, int>{};
  int get answerSeconds => rush ? wordRushSeconds : popularAnswerSeconds;
  String get turnLabel => '${s.teams[active]} · ${player(active)}';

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
      corrections.isNotEmpty ||
      marks.asMap().entries.any((e) => (e.value == 'Σωστό') != awarded[e.key]);
  bool needsCorrectionWord(int i) =>
      awarded[i] && (marks[i] == 'Λήξη' || marks[i] == 'Πάσο');
  bool get missingCorrectionWord =>
      rush &&
      marks.asMap().keys.any(
        (i) =>
            needsCorrectionWord(i) && (disputeWords[i]?.trim().isEmpty ?? true),
      );
  bool get canLock =>
      !missingCorrectionWord && (!edited || split || approvals.length == 2);
  bool split = false;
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
    if (phase != _Phase.ready || (rush && readyTeams.length != 2)) return;
    phase = _Phase.countdown;
    startClock(3, () {
      s.seen(card);
      nextAnswer();
    });
    checkpoint();
  }

  void nextAnswer() {
    phase = _Phase.live;
    startClock(answerSeconds, () {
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
    final submitted = input.text.trim();
    if (submitted.isEmpty) return;
    input.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    for (int i = 0; i < 5; i++) {
      final row = rows[i];
      if (!matchesSurveyAnswer(row as RowData, submitted)) continue;
      if (revealed.containsKey(i)) {
        playCue(context, GameCue.wrong);
        miss('Έχει ήδη ανοίξει.');
        return;
      }
      revealed[i] = active;
      playCue(context, GameCue.correct);
      feedback = 'Σωστό! Θέση ${i + 1} · ${row['label']} · +${5 - i}';
      if (stealing || revealed.length == 5) {
        accept(() => phase = _Phase.review);
      } else {
        nextAnswer();
      }
      return;
    }
    playCue(context, GameCue.wrong);
    unmatched.add((team: active, answer: submitted));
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
    return [
      ...revealed.entries,
      for (final entry in corrections.entries)
        MapEntry(entry.value, unmatched[entry.key].team),
    ].where((e) => e.value == team).fold<int>(0, (sum, e) => sum + 5 - e.key);
  }

  void disagree() => accept(() {
    corrections.clear();
    for (int i = 0; i < marks.length; i++) {
      if (marks[i] != 'Σωστό') awarded[i] = false;
    }
    approvals.clear();
    split = true;
  });

  void lock() {
    if (phase != _Phase.review || !canLock) return;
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
      split = false;
      marks.clear();
      disputeWords.clear();
      readyTeams.clear();
      unmatched.clear();
      corrections.clear();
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

  Widget approvalsPanel() => split
      ? NoAgreement(settled: true, onPressed: disagree)
      : Column(
          children: [
            note('Οι αρχηγοί εγκρίνουν τη διόρθωση'),
            for (int i = 0; i < 2; i++)
              CheckboxListTile(
                title: Text(s.teams[i]),
                value: approvals.contains(i),
                onChanged: (v) => accept(() {
                  if (v == true) {
                    approvals.add(i);
                  } else {
                    approvals.remove(i);
                  }
                }),
              ),
            NoAgreement(settled: false, onPressed: disagree),
          ],
        );

  String share(int i) {
    final percent = (100 * rows[i]['count'] / card['sampleSize']).round();
    return percent < 1 ? 'κάτω από 1 %' : '$percent %';
  }

  /// The five places as everyone may see them. Closed ones stay on the host.
  LanBoard get publicBoard {
    final all = phase == _Phase.review;
    return LanBoard(
      title: card['question'] as String,
      top: '',
      bottom: '',
      items: [
        for (int i = 0; i < 5; i++)
          if (all || revealed.containsKey(i))
            LanItem(
              rows[i]['label'],
              value: share(i),
              right: revealed.containsKey(i),
            )
          else
            const LanItem(LanItem.hidden),
      ],
    );
  }

  List<Widget> surveyBoard() => [
    for (final (i, item) in publicBoard.items.indexed)
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: [
              SizedBox(width: 26, child: Text('${i + 1}')),
              Expanded(
                child: Text(
                  item.label,
                  semanticsLabel: item.label == LanItem.hidden
                      ? 'Κλειστή απάντηση'
                      : null,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (item.value case final value?) ...[
                const SizedBox(width: 8),
                Text(value),
              ],
              const SizedBox(width: 12),
              Text('+${5 - i}'),
            ],
          ),
        ),
      ),
  ];

  Widget surveySample() => note(
    [
      card['population'],
      'Δείγμα: ${card['sampleSize']}',
      if (card['measure'] case final String measure)
        '$measure, όσες επιλογές θέλει ο καθένας',
    ].join(' · '),
  );

  Widget surveySource() {
    final title = card['source'];
    final citation = title is String && title.trim().isNotEmpty
        ? [?card['author'], title, card['date']].join(' · ')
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
            split = false;
          }),
        ),
      for (int i = 0; i < marks.length; i++)
        if (marks[i] == 'Αμφισβήτηση' || needsCorrectionWord(i))
          TextFormField(
            key: ValueKey((round, i)),
            initialValue: disputeWords[i],
            decoration: InputDecoration(
              labelText: 'Λέξη στη σειρά ${i + 1}',
              helperText: needsCorrectionWord(i)
                  ? 'Ποια λέξη ακούστηκε πριν λήξει ο χρόνος;'
                  : null,
              helperMaxLines: 2,
            ),
            onChanged: (word) => accept(() {
              disputeWords[i] = word;
              approvals.clear();
              split = false;
            }),
          ),
      if (edited || split) approvalsPanel(),
    ] else ...[
      heading(card['question']),
      surveySample(),
      ...surveyBoard(),
      if (feedback.isNotEmpty) note(feedback),
      surveySource(),
      if (unmatched.isNotEmpty)
        note(
          'Διορθώστε μόνο ό,τι είχε ήδη καταχωριστεί πριν κλείσει ο πίνακας.',
        ),
      for (int i = 0; i < unmatched.length; i++)
        DropdownButtonFormField<int>(
          key: ValueKey((round, i, corrections[i])),
          initialValue: corrections[i] ?? -1,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: '${s.teams[unmatched[i].team]} · ${unmatched[i].answer}',
          ),
          items: [
            const DropdownMenuItem(value: -1, child: Text('Χωρίς πόντους')),
            for (int j = 0; j < 5; j++)
              if (!revealed.containsKey(j) &&
                  (!corrections.containsValue(j) || corrections[i] == j))
                DropdownMenuItem(
                  value: j,
                  child: Text('Θέση ${j + 1} · ${rows[j]['label']}'),
                ),
          ],
          onChanged: (value) => accept(() {
            approvals.clear();
            split = false;
            if (value == null || value < 0) {
              corrections.remove(i);
            } else {
              corrections[i] = value;
            }
          }),
        ),
      if (edited || split) approvalsPanel(),
    ],
    scoreBar(),
    primary('Κλείδωμα σκορ', canLock ? lock : null),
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
            note('Ξεκινά ${player(lead)}. Πέντε λέξεις ο καθένας, εναλλάξ.'),
            note(limit),
            note(card['validityRule']),
            note(
              'Μετρήστε γράμματα στο βασικό λήμμα χωρίς παύλες. Ο κριτής πατά αμέσως την απόφαση. Ο επόμενος έχει $wordRushSeconds″.',
            ),
            for (int i = 0; i < 2; i++)
              CheckboxListTile(
                title: Text('Έτοιμη ομάδα · ${s.teams[i]}'),
                value: readyTeams.contains(i),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    readyTeams.add(i);
                  } else {
                    readyTeams.remove(i);
                  }
                }),
              ),
          ] else ...[
            surveySample(),
            note(
              'Απαντά ${player(lead)}. Βρείτε τις πέντε δημοφιλέστερες απαντήσεις.',
            ),
            note(
              'Ο κριτής σταματά τα $popularAnswerSeconds″ μόλις ακούσει την απάντηση και μετά την καταχωρίζει. Στο πρώτο λάθος, η άλλη ομάδα έχει μία ευκαιρία.',
            ),
          ],
          PowerStart(
            key: powerStart,
            attempt: round,
            teams: rush ? const [0, 1] : [lead],
            onStart: start,
            enabled: !rush || readyTeams.length == 2,
          ),
        ];
      case _Phase.countdown:
        return [RoundTimer(seconds: seconds, showSecondsMark: false)];
      case _Phase.live:
        return [
          heading(rush ? card['prompt'] : card['question']),
          if (rush) note(limit) else ...surveyBoard(),
        ];
      case _Phase.type:
        return [
          note(card['question']),
          TextField(
            controller: input,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Τελική απάντηση'),
            onSubmitted: (_) => checkAnswer(),
          ),
        ];
      case _Phase.steal:
        return [
          note(feedback),
          heading(s.teams[1 - lead]),
          note('Μία ευκαιρία σε $popularAnswerSeconds″'),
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
            compact: true,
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
      round: phase == _Phase.done ? null : '${round + 1} / $rounds',
      revision: (
        round,
        word,
        revealed.length,
        stealing,
        approvals.length,
        split,
        readyTeams.length,
      ),
      teams: s.teams,
      scores: scores,
      active: actor,
      player: actor == null ? null : player(actor),
      seconds: switch (phase) {
        _Phase.live || _Phase.countdown => seconds,
        _ => null,
      },
      prompt: rush && exposed ? card['prompt'] as String : null,
      board: !rush && exposed ? publicBoard : null,
      secret: rush && live ? limit : null,
      judgeSecret: rush && live
          ? '$limit\n${card['validityRule']}'
          : !rush && exposed && feedback.isNotEmpty
          ? feedback
          : null,
      paused: paused,
      onDisconnect: () => SessionTable.pauseOf(context),
      actions: {
        if (!paused &&
            phase == _Phase.ready &&
            (!rush || readyTeams.length == 2))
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
        if (reviewing && canLock) 'Κλείδωμα σκορ': lock,
      },
      child: buildBoard(judgePanel),
    );
  }

  Widget buildBoard(Widget? judgePanel) => phase == _Phase.live
      ? TimedBoard(
          timer: RoundTimer(seconds: seconds),
          status: [
            Text(
              rush ? '$turnLabel · ${marks.length + 1}/10' : turnLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (!rush && feedback.isNotEmpty)
              Text(
                feedback,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
          content: body(),
          actions: rush
              ? rushButtons()
              : [primary('Δόθηκε απάντηση', openInput)],
          judge: judgePanel,
        )
      : phase == _Phase.type
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: body(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: primary('Έλεγχος', checkAnswer),
            ),
          ],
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
