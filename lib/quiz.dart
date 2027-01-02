import 'package:material_ui/material_ui.dart';
import 'cue_flash.dart';
import 'hub.dart' show SessionTable;
import 'judge.dart';
import 'lan/board.dart';
import 'lan/bridge.dart';
import 'round_rules.dart';
import 'round_ui.dart';
import 'session.dart';
import 'settings.dart';
import 'tournament.dart';

enum _Step {
  handoff,
  ready,
  countdown,
  read,
  buzz,
  answer,
  judge,
  review,
  done,
}

class QuizGame extends StatefulWidget {
  const QuizGame({super.key, required this.session});
  final Session session;
  @override
  State<QuizGame> createState() => _QuizGameState();
}

class _QuizGameState extends State<QuizGame> with RoundClock<QuizGame> {
  Session get s => widget.session;
  late final pool = List<RowData>.of(s.cards);
  final scores = [0, 0];
  int index = 0, streak = 0;
  int orderVersion = 0;
  final rankList = GlobalKey<ReorderableListState>();
  int? lifted;
  final powerStart = GlobalKey<PowerStartState>();
  int rapidPoints = 0;
  int? fastest;
  late RowData card;
  List<RowData> order = [], solution = [];
  bool success = false, expired = false;
  bool? initialDecision;
  final approvals = <int>{};
  final readyTeams = <int>{};
  bool get changed => initialDecision != null && initialDecision != success;
  bool split = false;
  bool get canLock => !changed || split || approvals.length == s.teams.length;
  late _Step phase = opening;
  bool get rank => s.game == 'Rank It';

  /// Rapid Fire has one team and nothing to prepare, so one press starts it.
  _Step get opening => rank || buzzer ? _Step.handoff : _Step.ready;

  /// A decision locks by itself, unless the judge takes it back in time.
  /// After a pass or a timeout the answer is still to be read aloud.
  static const _lockSeconds = 3;
  bool locking = false;
  bool _covered = false;

  /// A sheet over the game hides the way back. The time starts again after it.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = ModalRoute.isCurrentOf(context) == false;
    if (covered == _covered) return;
    _covered = covered;
    if (!locking) return;
    if (covered) {
      stopClock();
      seconds = _lockSeconds;
    } else {
      startClock(_lockSeconds, lock);
    }
  }

  String get acceptedAnswer =>
      [card['answer'], ...?card['aliases'] as List?].join(' / ');
  bool get buzzer => sharedAttempt(s.game, attempt);
  int get turn => rank ? index : index ~/ 3;
  int get attempt => rank || index < 12 ? turn : index - 8;
  int get team => attemptLead(s.game, s.first, attempt);
  String get player => s.players[team][(turn ~/ 2) % s.players[team].length];
  int get points => quizValue(s.game, attempt, streak);
  String get level => const ['Easy', 'Medium', 'Hard', 'Expert'][points - 1];
  String get title => rank
      ? 'Rank It  •  ${index + 1}/8'
      : buzzer
      ? 'Fastest Finger  •  ${index - 11}/3'
      : 'Rapid Fire  •  ${turn + 1}/4  •  ${index % 3 + 1}/3';
  bool get solved => List.generate(
    order.length,
    (i) => order[i] == solution[i],
  ).every((ok) => ok);

  @override
  void initState() {
    super.initState();
    final resume = s.resume;
    if (resume == null) return;
    index = resume['index'] as int;
    scores.setAll(0, List<int>.from(resume['scores'] as List));
    streak = resume['streak'] as int;
    rapidPoints = resume['rapidPoints'] as int;
  }

  void checkpoint() {
    s.checkpoint?.call({
      'index': index,
      'scores': List.of(scores),
      'streak': streak,
      'rapidPoints': rapidPoints,
    });
  }

  void accept(VoidCallback update) {
    setState(update);
    checkpoint();
  }

  void readyTeam(int team) {
    if (!buzzer || phase != _Step.handoff || !readyTeams.add(team)) return;
    accept(() {
      if (readyTeams.length == s.teams.length) phase = _Step.ready;
    });
  }

  void begin() {
    if (phase != _Step.ready) return;
    phase = _Step.countdown;
    startClock(3, reveal);
    checkpoint();
  }

  void reveal() {
    card = pool.removeAt(pool.indexWhere((e) => e['level'] == level));
    s.seen(card);
    if (rank) {
      solution = List<RowData>.from(card['items'] as List)
        ..sort((a, b) => (a['value'] as num).compareTo(b['value'] as num));
      if (card['direction'] == 'descending')
        solution = solution.reversed.toList();
      order = List.of(solution)..shuffle();
      if (solved) order.add(order.removeAt(0));
      phase = _Step.answer;
      startClock(
        rankItSeconds(attempt),
        () => submit(timeout: true),
        warn: true,
      );
      checkpoint();
    } else if (buzzer) {
      phase = _Step.buzz;
      startClock(10, () => submit(timeout: true), warn: true);
      checkpoint();
    } else {
      accept(() => phase = _Step.read);
    }
  }

  void answer([int? who]) {
    if (phase != _Step.buzz && phase != _Step.read) return;
    fastest = who;
    phase = _Step.answer;
    startClock(buzzer ? 5 : 10, () => submit(timeout: true), warn: true);
    checkpoint();
  }

  void submit({bool timeout = false}) {
    if (phase != _Step.answer && phase != _Step.buzz) return;
    stopClock();
    accept(() {
      expired = timeout;
      success = rank && solved;
      phase = rank || timeout ? _Step.review : _Step.judge;
    });
    if (timeout) {
      playCue(context, GameCue.timeout);
    } else if (rank) {
      playCue(context, success ? GameCue.correct : GameCue.wrong);
    }
  }

  void pass() {
    if (phase != _Step.answer || rank) return;
    submit();
    judge(false, skipped: true);
  }

  void judge(bool correct, {bool skipped = false, bool remote = false}) {
    if (phase != _Step.judge) return;
    if (!skipped && initialDecision == null) {
      playCue(context, correct ? GameCue.correct : GameCue.wrong);
    }
    accept(() {
      initialDecision ??= correct;
      approvals.clear();
      split = false;
      success = correct;
      phase = _Step.review;
    });
    // A screen reader needs longer than that to reach the way back, and a
    // judge on another phone may have one that this phone does not know of.
    if (skipped ||
        remote ||
        changed ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    locking = true;
    startClock(_lockSeconds, lock);
  }

  void reconsider() {
    if (phase != _Step.review) return;
    stopClock();
    accept(() {
      locking = false;
      phase = _Step.judge;
    });
  }

  void disagree() => accept(() {
    success = false;
    approvals.clear();
    split = true;
  });

  void lock() {
    if (phase != _Step.review || !canLock) return;
    stopClock();
    locking = false;
    final tournament = TournamentScope.maybeOf(context);
    final earned = success ? points : 0;
    scores[fastest ?? team] += earned;
    if (buzzer) {
      for (int i = 0; i < scores.length; i++) {
        scores[i] +=
            tournament?.settle(attempt, i, i == fastest ? earned : 0) ?? 0;
      }
    } else if (rank) {
      scores[team] += tournament?.settle(attempt, team, earned) ?? 0;
    } else {
      rapidPoints += earned;
      if (index % 3 == 2) {
        scores[team] += tournament?.settle(attempt, team, rapidPoints) ?? 0;
        rapidPoints = 0;
      }
      streak = (index % 3 == 2 || !success) ? 0 : streak + 1;
    }
    index++;
    if (attempt == attemptCount(s.game)) {
      phase = _Step.done;
      s.finish(List.of(scores));
      return;
    }
    final sameRapidFireTurn = !rank && !buzzer && index % 3 != 0;
    accept(() {
      readyTeams.clear();
      fastest = null;
      initialDecision = null;
      approvals.clear();
      split = false;
      success = false;
      expired = false;
      phase = opening;
    });
    if (sameRapidFireTurn) reveal();
  }

  void cancelDrag() {
    lifted = null;
    rankList.currentState?.cancelReorder();
  }

  /// The lifted row is drawn above the pause cover, so it must not stay there.
  void cancelDragAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cancelDrag();
    });
  }

  void move(int i, int to) {
    if (phase != _Step.answer) return;
    // A row held during another move would land by outdated positions.
    cancelDrag();
    accept(() {
      order.insert(to, order.removeAt(i));
      orderVersion++;
    });
  }

  Widget heading(String message) => Text(
    message,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
  );
  Widget hint(String message) => Text(
    message,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 16, height: 1.35),
  );
  Widget button(String text, VoidCallback? onPressed) =>
      FilledButton(onPressed: onPressed, child: Text(text));
  Widget get time => RoundTimer(seconds: seconds);
  Widget ranking(bool paused) => ReorderableList(
    key: rankList,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: order.length,
    onReorderStart: (i) {
      lifted = i;
      if (paused) cancelDragAfterFrame();
    },
    // Apply on release, so submitting or lifting the next row cannot outrun
    // the drop animation.
    onReorderEnd: (gap) {
      final from = lifted;
      cancelDrag();
      if (from == null) return;
      final to = gap > from ? gap - 1 : gap;
      if (to != from) move(from, to);
    },
    onReorderItem: (_, _) {},
    proxyDecorator: (child, _, _) => Transform.scale(scale: 1.03, child: child),
    itemBuilder: (_, i) => KeyedSubtree(
      key: ObjectKey(order[i]),
      child: Card(
        key: Key('position-$i'),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: i,
              child: Container(
                color: Colors.transparent,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: const Icon(Icons.drag_indicator, size: 20),
              ),
            ),
            Expanded(
              child: ReorderableDelayedDragStartListener(
                index: i,
                child: Text(
                  order[i]['label'],
                  // The place is spoken, never printed beside the option.
                  semanticsLabel:
                      '${order[i]['label']}, θέση ${i + 1} από ${order.length}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              tooltip: 'Πάνω • ${order[i]['label']}',
              onPressed: i == 0 ? null : () => move(i, i - 1),
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              tooltip: 'Κάτω • ${order[i]['label']}',
              onPressed: i == order.length - 1 ? null : () => move(i, i + 1),
              icon: const Icon(Icons.arrow_downward),
            ),
          ],
        ),
      ),
    ),
  );
  String get top => card['top'] as String? ?? 'Πρώτο';
  String get bottom => card['bottom'] as String? ?? 'Τελευταίο';
  String shown(RowData item) =>
      item['shown'] as String? ?? '${item['value']} ${card['unit']}';

  /// A place of the correct order, and whether the team had it there.
  LanItem answerItem(int i) => LanItem(
    solution[i]['label'],
    value: shown(solution[i]),
    right: order[i] == solution[i],
  );

  Widget zone(int i) => Expanded(
    child: RotatedBox(
      quarterTurns: i == 0 ? 2 : 0,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: i == 0
              ? const Color(0xff6331c6)
              : const Color(0xff006857),
          minimumSize: const Size(0, 94),
        ),
        onPressed: () => answer(i),
        child: Text(s.teams[i], maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final paused =
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) == false;
    final answering = !paused && phase == _Step.answer;
    final reading = !paused && phase == _Step.read;
    final buzzing = !paused && phase == _Step.buzz;
    final judging = !paused && phase == _Step.judge;
    final reviewing = !paused && phase == _Step.review;
    final active = phase == _Step.done || phase == _Step.buzz
        ? null
        : fastest ?? team;
    final judgeWords = answering && !rank
        ? <String>[
            card['answer'] as String,
            ...?((card['aliases'] as List?)?.cast<String>()),
          ]
        : null;
    final version = orderVersion;
    void reorder(int from, int to) {
      if (version == orderVersion) move(from, to);
    }

    if (paused && lifted != null) cancelDragAfterFrame();

    return LanFrame(
      game: s.game,
      phase: phase.name,
      round: switch (phase) {
        _Step.done => null,
        _ when rank => '${index + 1} / 8',
        _ when buzzer => '${index - 11} / 3',
        _ => '${turn + 1} / 4',
      },
      revision: (
        index,
        orderVersion,
        success,
        approvals.length,
        split,
        readyTeams.length,
      ),
      teams: s.teams,
      scores: scores,
      active: active,
      judge: phase == _Step.done ? null : 1 - (fastest ?? team),
      player: active != null && !buzzer ? player : null,
      seconds: switch (phase) {
        _Step.countdown || _Step.buzz || _Step.answer => seconds,
        // Connected phones show it, and drop a tap that comes too late.
        _Step.review when locking => seconds,
        _ => null,
      },
      prompt: buzzer && (buzzing || answering || judging || reviewing)
          ? card['prompt'] as String
          : null,
      board: rank && (answering || reviewing)
          ? LanBoard(
              title: card['criterion'] as String,
              top: top,
              bottom: bottom,
              items: answering
                  ? [for (final item in order) LanItem(item['label'])]
                  : [for (int i = 0; i < solution.length; i++) answerItem(i)],
            )
          : null,
      secret: answering && !rank && !buzzer ? card['prompt'] as String : null,
      judgeSecret: switch (true) {
        _
            when !rank &&
                (reading || (!buzzer && answering) || judging || reviewing) =>
          "${card['prompt']}\nΑπάντηση • $acceptedAnswer",
        _ => null,
      },
      judgeWords: buzzer ? null : judgeWords,
      paused: paused,
      onDisconnect: () => SessionTable.pauseOf(context),
      buzz: buzzing ? answer : null,
      actions: {
        if (!paused && phase == _Step.handoff && !buzzer)
          'Έτοιμοι': () => accept(() => phase = _Step.ready),
        if (!paused && phase == _Step.ready)
          'Έναρξη': () => powerStart.currentState?.start(),
        if (answering && rank) ...{
          for (int i = 0; i < order.length; i++) ...{
            if (i > 0) BoardView.up(i): () => reorder(i, i - 1),
            if (i < order.length - 1)
              BoardView.down(i): () => reorder(i, i + 1),
          },
          'Υποβολή': submit,
        },
        if (answering && !rank) 'Απάντηση': submit,
      },
      judgeActions: {
        if (reading) 'Χρόνος 10″': answer,
        if (answering && !rank) 'Πάσο': pass,
        if (judging) ...{
          'Σωστό': () => judge(true, remote: true),
          'Λάθος': () => judge(false, remote: true),
        },
        if (reviewing && !rank && !expired) 'Αλλαγή απόφασης': reconsider,
        if (reviewing && canLock) 'Κλείδωμα': lock,
      },
      child: buildBoard(
        judgeWords != null &&
                (buzzer ? lan.hostJudgeAllowed : lan.localJudgeAllowed)
            ? JudgePanel(
                game: s.game,
                card: '$index:$fastest',
                turn: (s, buzzer ? 'buzzer $index' : turn),
                words: judgeWords,
                seconds: seconds,
              )
            : null,
        paused,
      ),
    );
  }

  Widget buildBoard(Widget? judgePanel, bool paused) {
    if (phase == _Step.countdown)
      return RoundTimer(seconds: seconds, showSecondsMark: false);
    if (phase == _Step.done) return const SizedBox.shrink();
    final verdict = Verdict(
      success ? 'Σωστά!  +$points' : 'Χωρίς πόντο',
      correct: success,
    );
    final content = <Widget>[
      if (phase != _Step.buzz && !(rank && phase == _Step.answer))
        hint('${s.teams[0]}  ${scores[0]}   •   ${scores[1]}  ${s.teams[1]}'),
      if (!(rank && phase == _Step.answer)) hint(title),
      if (!(rank && phase == _Step.answer))
        Center(
          child: RoundGameBadge(
            game: s.game,
            tint: Color(rank ? 0xff91adff : 0xffffca58),
          ),
        ),
      if (phase == _Step.handoff || phase == _Step.ready) ...[
        heading(buzzer ? 'Και οι δύο ομάδες' : '${s.teams[team]} • $player'),
        hint('$level  ·  +$points'),
        hint(
          rank
              ? 'Δείτε μαζί όλες τις επιλογές, συζητήστε και βάλτε τες στη σειρά με σύρσιμο ή με τα βέλη. Έχετε ${rankItSeconds(attempt)}″. Υποβάλετε μόλις συμφωνήσετε.'
              : buzzer
              ? 'Βάλτε το κινητό ανάμεσα στις ομάδες. Πατήστε πρώτοι το όνομά σας μέσα σε 10″ και απαντήστε σε 5″.'
              : 'Διαβάζει ο κριτής της ομάδας ${s.teams[1 - team]}. Απαντά $player από την ομάδα ${s.teams[team]}. Ο κριτής ξεκινά τα 10″ μετά την ανάγνωση.',
        ),
        if (phase == _Step.handoff && buzzer)
          for (int i = 0; i < s.teams.length; i++)
            button(
              readyTeams.contains(i)
                  ? '${s.teams[i]} · Έτοιμοι'
                  : 'Έτοιμη ομάδα · ${s.teams[i]}',
              readyTeams.contains(i) ? null : () => readyTeam(i),
            )
        else if (phase == _Step.handoff)
          button('Έτοιμοι', () => accept(() => phase = _Step.ready))
        else
          PowerStart(
            key: powerStart,
            attempt: attempt,
            teams: buzzer ? const [0, 1] : [team],
            onStart: begin,
          ),
      ],
      if (phase == _Step.buzz) ...[heading(card['prompt'])],
      if (phase == _Step.read) ...[
        hint('Απαντά $player · $level · +$points'),
        heading(card['prompt']),
        button('Χρόνος 10″', () => answer()),
      ],
      if (phase == _Step.answer) ...[
        if (buzzer) heading(s.teams[fastest!]),
        if (rank) ...[
          Text(
            card['criterion'],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          BoardEnd(top, top: true),
          ranking(paused),
          BoardEnd(bottom, top: false),
        ] else
          heading(card['prompt']),
      ],
      if (phase == _Step.judge || phase == _Step.review) ...[
        if (expired) hint('Έληξε ο χρόνος'),
        if (rank) ...[
          hint(card['criterion']),
          verdict,
          heading('Σωστή σειρά'),
          BoardEnd(top, top: true),
          for (int i = 0; i < solution.length; i++) BoardAnswer(answerItem(i)),
          BoardEnd(bottom, top: false),
          if (card['evidence'] case final String source)
            Text(
              'Πηγή: $source',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14),
            ),
        ] else ...[
          hint(card['prompt']),
          heading('Απάντηση • $acceptedAnswer'),
          if (fastest != null) hint(s.teams[fastest!]),
        ],
        if (phase == _Step.judge) ...[
          button('Σωστό', () => judge(true)),
          OutlinedButton(
            onPressed: () => judge(false),
            child: const Text('Λάθος'),
          ),
        ] else ...[
          if (!rank) verdict,
          if (!rank && !expired)
            TextButton(
              onPressed: reconsider,
              child: const Text('Αλλαγή απόφασης'),
            ),
          if (split)
            NoAgreement(settled: true, onPressed: disagree)
          else if (changed) ...[
            hint(
              'Για την αλλαγή χρειάζεται έγκριση και από τους δύο αρχηγούς.',
            ),
            for (int i = 0; i < s.teams.length; i++)
              CheckboxListTile(
                title: Text('Έγκριση • ${s.teams[i]}'),
                value: approvals.contains(i),
                onChanged: (value) => accept(() {
                  if (value == true) {
                    approvals.add(i);
                  } else {
                    approvals.remove(i);
                  }
                }),
              ),
            NoAgreement(settled: false, onPressed: disagree),
          ],
          button('Κλείδωμα', canLock ? lock : null),
          if (locking)
            hint('Κλειδώνει μόνο του σε $seconds″.')
          else if (!rank && !buzzer && index % 3 < 2)
            hint('Με το κλείδωμα ανοίγει η επόμενη ερώτηση της ίδιας ομάδας.'),
        ],
      ],
    ];
    return Column(
      children: [
        if (phase == _Step.answer && rank)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              time,
              const SizedBox(width: 10),
              Flexible(child: Text('Επιλογές: ${order.length}')),
            ],
          )
        else if (phase == _Step.answer || phase == _Step.buzz)
          time,
        Expanded(
          child: Center(
            child: Scrollbar(
              child: SingleChildScrollView(
                key: ValueKey(phase),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in content)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: item,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (phase == _Step.buzz)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [zone(0), const SizedBox(width: 8), zone(1)]),
          ),
        if (phase == _Step.answer)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                button(rank ? 'Υποβολή' : 'Απάντησαν', () => submit()),
                if (!rank)
                  TextButton(onPressed: pass, child: const Text('Πάσο')),
                if (judgePanel != null) judgePanel,
              ],
            ),
          ),
      ],
    );
  }
}
