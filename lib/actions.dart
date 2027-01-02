import 'package:material_ui/material_ui.dart';
import 'game_art.dart';
import 'hub.dart' show SessionTable;
import 'judge.dart';
import 'lan/bridge.dart';
import 'round_rules.dart';
import 'round_ui.dart';
import 'session.dart';
import 'settings.dart';
import 'tournament.dart';

class ActionGame extends StatefulWidget {
  const ActionGame({super.key, required this.session});
  final Session session;
  @override
  State<ActionGame> createState() => _Actions();
}

enum _Stage { handoff, ready, countdown, reading, live, rebound, review, done }

class _Actions extends State<ActionGame> with RoundClock<ActionGame> {
  Session get s => widget.session;
  bool get head => s.game == 'Head Guess';
  bool get ten => s.game == 'Ten Seconds';
  int get rounds => attemptCount(s.game);
  int turn = 0, draw = 0;
  int get owner => attemptLead(s.game, s.first, turn);
  bool rebound = false;
  int get team => rebound ? 1 - owner : owner;
  String get player => s.players[team][(turn ~/ 2) % s.players[team].length];
  final scores = [0, 0];
  final log = <({String term, String call, int worth})>[];

  /// The team has said its one word for this Head Guess card.
  bool helped = false;
  final changes = <int>{}, approved = <int>{};
  bool split = false;
  bool get canLock => changes.isEmpty || split || approved.length == 2;
  int get value => actionValue(half: rebound || helped);
  bool success(int i) => (log[i].call == 'Σωστό') != changes.contains(i);
  int get points => [
    for (int i = 0; i < log.length; i++)
      if (success(i)) log[i].worth,
  ].fold(0, (sum, worth) => sum + worth);
  String get variant => switch (s.profile) {
    'Casual' => ['Classic', 'Classic', 'Modifier'],
    'Competitive' => ['Modifier', 'Plot Twist', 'Plot Twist'],
    _ => ['Classic', 'Plot Twist', 'Modifier'],
  }[turn ~/ 2];
  final used = <String>{};
  _Stage phase = _Stage.handoff;
  late RowData card;
  bool get twist => card['variant'] == 'Plot Twist';
  bool creditAllowed = true;
  final powerStart = GlobalKey<PowerStartState>();

  @override
  void initState() {
    super.initState();
    final resume = s.resume;
    if (resume == null) return;
    turn = resume['turn'] as int;
    scores.setAll(0, List<int>.from(resume['scores'] as List));
    final reboundCardId = resume['reboundCardId'];
    if (ten && reboundCardId != null) {
      card = s.cards.firstWhere((row) => row['id'] == reboundCardId);
      rebound = true;
      phase = _Stage.rebound;
    }
  }

  void checkpoint() {
    s.checkpoint?.call({
      'turn': turn,
      'scores': List.of(scores),
      if (rebound) 'reboundCardId': card['id'],
    });
  }

  void reveal() {
    helped = false;
    if (head || ten) {
      card = s.cards[draw++ % s.cards.length];
    } else {
      card = s.cards.firstWhere(
        (c) => c['variant'] == variant && !used.contains(c['id']),
      );
      used.add(card['id'] as String);
    }
    s.seen(card);
  }

  void accept(VoidCallback update) {
    setState(update);
    checkpoint();
  }

  void begin() {
    if (phase != _Stage.ready) return;
    phase = _Stage.countdown;
    checkpoint();
    startClock(3, () {
      reveal();
      if (ten) {
        accept(() => phase = _Stage.reading);
      } else {
        play(head ? 90 : 45);
      }
    });
  }

  void play(int duration) {
    phase = _Stage.live;
    startClock(duration, () => mark('Λήξη'), warn: true);
    checkpoint();
  }

  void mark(String call) {
    if (phase != _Stage.live) return;
    final term =
        (head
                ? card['target']
                : ten
                ? card['prompt']
                : card['action'])
            as String;
    log.add((term: term, call: call, worth: value));
    final cue = switch (call) {
      'Σωστό' => GameCue.correct,
      'Παράβαση' => GameCue.wrong,
      'Λήξη' => GameCue.timeout,
      _ => null,
    };
    if (cue != null) playCue(context, cue);
    if (head && call != 'Λήξη') {
      accept(reveal);
      return;
    }
    creditAllowed = !twist || seconds <= 30;
    stopClock();
    accept(() => phase = _Stage.review);
  }

  void help() {
    if (phase != _Stage.live || helped) return;
    accept(() => helped = true);
  }

  void lock() {
    if (phase != _Stage.review || !canLock) return;
    final earned = points;
    final offer =
        ten && !rebound && !split && offersRebound(owner, earned, scores);
    final bonus = rebound
        ? 0
        : TournamentScope.maybeOf(context)?.settle(turn, team, earned) ?? 0;
    scores[team] += earned + bonus;
    log.clear();
    changes.clear();
    approved.clear();
    split = false;
    rebound = offer;
    if (offer) {
      accept(() => phase = _Stage.rebound);
      return;
    }
    if (++turn == rounds) {
      phase = _Stage.done;
      s.finish(List.of(scores));
      return;
    }
    accept(() => phase = _Stage.handoff);
  }

  void disagree() => accept(() {
    changes.removeWhere(success);
    approved.clear();
    split = true;
  });

  Widget button(String text, VoidCallback? perform, {bool secondary = false}) {
    final expected = phase;
    final version = draw;
    final index = turn;
    void run() {
      if (phase == expected && version == draw && index == turn)
        perform?.call();
    }

    final fn = perform == null ? null : run;
    return secondary
        ? OutlinedButton(
            onPressed: fn,
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            child: Text(text),
          )
        : FilledButton(onPressed: fn, child: Text(text));
  }

  Widget title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 26),
  );
  Widget note(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 16, height: 1.35),
  );
  Widget panel(List<Widget> children) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Color(
        head
            ? 0xff71d6fa
            : ten
            ? 0xffff9277
            : 0xffff9bcd,
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: DefaultTextStyle(
      style: const TextStyle(color: Color(0xff171328), fontSize: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [GameGlyph(s.game), const SizedBox(height: 8), ...children],
      ),
    ),
  );
  Widget get timer => RoundTimer(seconds: seconds);

  String get reboundTopic {
    final prompt = card['prompt'] as String;
    return prompt.replaceFirst(
      RegExp(r'^Πες (τρία|τρεις|τρεις διαφορετικές) ', caseSensitive: false),
      '',
    );
  }

  List<Widget> livePrompt() {
    final showTwist = twist && seconds <= 30;
    if (head)
      return [
        panel([
          Text(
            card['target'],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 35, fontWeight: FontWeight.w900),
          ),
          note(card['kind']),
        ]),
        note('Απαντάτε μόνο Ναι, Όχι ή Δεν ξέρω.'),
        if (helped)
          note('Δόθηκε βοήθεια · αξίζει +$value')
        else
          button('Βοήθεια · μία λέξη', help, secondary: true),
      ];
    if (ten)
      return [
        panel([title(rebound ? reboundTopic : card['prompt'])]),
        if (!rebound)
          note('Τρεις διαφορετικές απαντήσεις. Διορθώσεις μέχρι τη λήξη.'),
      ];
    return [
      panel([
        note(variant),
        title(card['action']),
        if (card['modifier'] != null) note(card['modifier']),
        if (twist && !showTwist) note('Ανατροπή σε ${seconds - 30}″'),
        if (showTwist) title(card['twist']),
        if (twist && !showTwist)
          note('Καθιστά • Μιμήσου την πρώτη πράξη με τα χέρια και τον κορμό.'),
        if (!twist || showTwist) note('Καθιστά • ${card['seatedAction']}'),
      ]),
    ];
  }

  List<Widget> review() => [
    title('Ανασκόπηση'),
    note('${s.teams[team]}  ·  +$points'),
    if (ten) note(card['validityRule']),
    if (ten && (rebound || !offersRebound(owner, 0, scores)))
      note("Ενδεικτικά • ${(card['examples'] as List).join(', ')}"),
    if (!ten && !head) note((card['accepted'] as List).join(' • ')),
    if (twist && creditAllowed)
      note((card['twistAccepted'] as List).join(' • ')),
    note(
      'Ο κριτής ελέγχει τις αποφάσεις. Επιλέξτε όσα ήταν σωστά πριν λήξει ο χρόνος.',
    ),
    for (int i = 0; i < log.length; i++)
      CheckboxListTile(
        value: success(i),
        title: Text(log[i].term),
        subtitle: Text(
          head && log[i].worth == 1
              ? '${log[i].call}  ·  με βοήθεια, +1'
              : log[i].call,
        ),
        onChanged: !creditAllowed
            ? null
            : (_) => accept(() {
                if (!changes.remove(i)) changes.add(i);
                approved.clear();
                split = false;
              }),
      ),
    if (split)
      NoAgreement(settled: true, onPressed: disagree)
    else if (changes.isNotEmpty) ...[
      note('Συμφωνούν και οι δύο αρχηγοί;'),
      for (int i = 0; i < 2; i++)
        CheckboxListTile(
          value: approved.contains(i),
          title: Text(s.teams[i]),
          onChanged: (v) => accept(() {
            if (v == true) {
              approved.add(i);
            } else {
              approved.remove(i);
            }
          }),
        ),
      NoAgreement(settled: false, onPressed: disagree),
    ],
    button('Κλείδωμα σκορ', canLock ? lock : null),
  ];
  List<Widget> content() => switch (phase) {
    _Stage.handoff => [
      note('${s.teams[0]}  ${scores[0]}   •   ${scores[1]}  ${s.teams[1]}'),
      note('Προσπάθεια ${turn + 1} / $rounds  •  ${s.teams[team]}'),
      title(player),
      note(
        head
            ? 'Κράτησε το κινητό στο μέτωπό σου με την οθόνη προς την ομάδα. Εσύ ρωτάς, εκείνοι απαντούν. Ένας συμπαίκτης χειρίζεται τα πλήκτρα.'
            : ten
            ? 'Δώσε το κινητό στον αντίπαλο κριτή. Διάβασε την πρόκληση πριν ξεκινήσεις το χρονόμετρο.'
            : 'Μόνο ο ηθοποιός και ο κριτής κοιτάζουν. Χωρίς ομιλία, ήχους, γράμματα, αντικείμενα ή δείξιμο.',
      ),
      button('Έτοιμος', () => accept(() => phase = _Stage.ready)),
    ],
    _Stage.ready => [
      title(
        head
            ? 'Τι είμαι; Σε 90″'
            : ten
            ? 'Τρεις σε 10″'
            : variant,
      ),
      note(
        head
            ? 'Η ομάδα λέει δυνατά την κατηγορία και μετά απαντά μόνο Ναι, Όχι ή Δεν ξέρω. +2 για κάθε κάρτα. Μία φορά σε κάθε κάρτα μπορεί να πει μία λέξη για βοήθεια, και τότε η κάρτα αξίζει +1.'
            : ten
            ? 'Χρειάζονται τρεις έγκυρες απαντήσεις για +2. Συνώνυμα και κλιτοί τύποι μετρούν μία φορά.'
            : '45″ για +2 πόντους. ${switch (variant) {
                'Classic' => 'Βρείτε την πράξη.',
                'Modifier' => 'Ακολούθησε τον τρόπο εκτέλεσης. Η ομάδα μαντεύει μόνο την πράξη.',
                _ => 'Στα 15″ θα δεις την ανατροπή. Χρειάζονται και τα δύο μέρη.',
              }}',
      ),
      SecretCardWarning(game: s.game),
      PowerStart(key: powerStart, attempt: turn, teams: [team], onStart: begin),
    ],
    _Stage.countdown => [RoundTimer(seconds: seconds, showSecondsMark: false)],
    _Stage.reading => [
      panel([title(card['prompt'])]),
      note('Διάβασε δυνατά και ξεκίνα τον χρόνο.'),
      button('Έναρξη 10″', () => play(10)),
    ],
    _Stage.rebound => [
      title('Comeback Rebound'),
      note(s.teams[team]),
      panel([title(reboundTopic)]),
      note('Μία νέα έγκυρη απάντηση σε $reboundSeconds″ για +1.'),
      button('Έναρξη $reboundSeconds″', () => play(reboundSeconds)),
    ],
    _Stage.live => livePrompt(),
    _Stage.review => review(),
    _Stage.done => [],
  };

  @override
  Widget build(BuildContext context) {
    final paused =
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.isCurrentOf(context) == false;
    final live = !paused && phase == _Stage.live;
    final reading = !paused && phase == _Stage.reading;
    final offer = !paused && phase == _Stage.rebound;
    final review = !paused && phase == _Stage.review;
    final twistReady = live && twist && seconds <= 30;
    final action = live && !head && !ten
        ? [
            card['action'],
            if (card['modifier'] != null) card['modifier'],
            if (twistReady) card['twist'],
            if (twist && !twistReady)
              'Καθιστά • Μιμήσου την πρώτη πράξη με τα χέρια και τον κορμό.',
            if (!twist || twistReady) 'Καθιστά • ${card['seatedAction']}',
          ].join('\n')
        : null;
    final publicPrompt = ten && (live || offer)
        ? (rebound
              ? 'Μία νέα απάντηση · $reboundTopic'
              : card['prompt'] as String)
        : head && live
        ? 'Τι είμαι; · ${card['kind']} · +$value'
        : null;
    final judgeWords = live
        ? switch (s.game) {
            'Head Guess' => <String>[
              card['target'] as String,
              ...?((card['aliases'] as List?)?.cast<String>()),
            ],
            'Ten Seconds' =>
              (card['examples'] as List?)?.cast<String>() ?? const <String>[],
            _ => const <String>[],
          }
        : null;
    final drawVersion = draw;
    void choose(String result) {
      if (draw == drawVersion) mark(result);
    }

    return LanFrame(
      game: s.game,
      phase: phase.name,
      round: phase == _Stage.done ? null : '${turn + 1} / $rounds',
      revision: (
        turn,
        draw,
        rebound,
        helped,
        twistReady,
        changes.length,
        approved.length,
        split,
      ),
      teams: s.teams,
      scores: scores,
      active: phase == _Stage.done ? null : team,
      player: phase == _Stage.done ? null : player,
      seconds: switch (phase) {
        _Stage.countdown || _Stage.live => seconds,
        _ => null,
      },
      prompt: publicPrompt,
      secret: action,
      judgeSecret: switch (true) {
        _ when ten && reading => card['prompt'] as String,
        _ when ten && (live || offer) => card['validityRule'] as String?,
        _ when head && live => card['target'] as String,
        _ => action,
      },
      judgeWords: judgeWords,
      paused: paused,
      onDisconnect: () => SessionTable.pauseOf(context),
      actions: {
        if (!paused && phase == _Stage.handoff)
          'Έτοιμος': () => accept(() => phase = _Stage.ready),
        if (!paused && phase == _Stage.ready)
          'Έναρξη': () => powerStart.currentState?.start(),
        if (live && !head && !ten) ...{
          if (!twist || twistReady) 'Σωστό': () => choose('Σωστό'),
          'Εγκατάλειψη': () => choose('Εγκατάλειψη'),
        },
      },
      judgeActions: {
        if (reading) 'Έναρξη 10″': () => play(10),
        if (offer) 'Έναρξη $reboundSeconds″': () => play(reboundSeconds),
        if (live) ...{
          if (head) 'Σωστό': () => choose('Σωστό'),
          if (ten) (rebound ? 'Σωστό' : 'Τρεις σωστές'): () => choose('Σωστό'),
          if (head || ten) 'Πάσο': () => choose('Πάσο'),
          if (!ten) 'Παράβαση': () => choose('Παράβαση'),
          if (head && !helped)
            'Βοήθεια · μία λέξη': () {
              if (draw == drawVersion) help();
            },
        },
        if (review && canLock) 'Κλείδωμα σκορ': lock,
      },
      child: buildBoard(
        judgeWords != null && lan.localJudgeAllowed
            ? JudgePanel(
                game: s.game,
                compact: true,
                card: '$turn:$draw:$rebound',
                turn: (s, turn, rebound),
                words: judgeWords,
                seconds: seconds,
              )
            : null,
      ),
    );
  }

  Widget buildBoard(Widget? judgePanel) => phase == _Stage.live
      ? TimedBoard(
          timer: timer,
          status: [if (rebound) note('Μία νέα απάντηση · ${s.teams[team]}')],
          content: livePrompt(),
          judge: judgePanel,
          actions: [
            button(
              ten && !rebound ? 'Τρεις σωστές' : 'Σωστό',
              twist && seconds > 30 ? null : () => mark('Σωστό'),
            ),
            if (head || ten)
              button('Πάσο', () => mark('Πάσο'), secondary: true)
            else
              button('Εγκατάλειψη', () => mark('Εγκατάλειψη'), secondary: true),
            if (!ten)
              button('Παράβαση', () => mark('Παράβαση'), secondary: true),
          ],
        )
      : Center(
          child: SingleChildScrollView(
            key: ValueKey(phase),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in content())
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
