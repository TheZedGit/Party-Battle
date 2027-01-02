import 'dart:async';
import 'dart:math';
import 'catalog.dart';
import 'lan/screens.dart';
import 'judge.dart';
import 'hub.dart';
import 'lan/bridge.dart';
import 'session.dart';
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'game.dart';
import 'round_rules.dart';
import 'round_ui.dart';
import 'recovery.dart';
import 'settings.dart';
import 'lobby.dart';
import 'tournament.dart';
import 'tournament_flow.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final deck = Deck.fromJson(
    await rootBundle.loadString('content/el/wordplay.json'),
  );
  final catalog = await Catalog.load();
  runApp(
    PartyBattle(
      deck: deck,
      catalog: catalog,
      recovery: await Recovery.load(deck, catalog),
      settings: await SettingsController.load(SqliteSettingsStore.open),
    ),
  );
}

class PartyBattle extends StatefulWidget {
  const PartyBattle({
    super.key,
    required this.deck,
    required this.catalog,
    this.recovery,
    this.settings,
  });
  final Recovery? recovery;
  final SettingsController? settings;
  final Catalog catalog;
  final Deck deck;
  @override
  State<PartyBattle> createState() => _PartyBattleState();
}

class _PartyBattleState extends State<PartyBattle> {
  late bool offer = widget.recovery?.pending != null;
  bool invalid = false;
  final _localSettings = SettingsController();
  SettingsController get settings => widget.settings ?? _localSettings;
  Recovery? get journal => widget.recovery;
  void _hold() => lan.holdForSave(journal!.saving.value);

  @override
  void initState() {
    super.initState();
    journal?.saving.addListener(_hold);
  }

  @override
  void dispose() {
    journal?.saving.removeListener(_hold);
    lan.holdForSave(false);
    _localSettings.dispose();
    super.dispose();
  }

  Widget single(NavigatorState nav, RowData data) {
    final title = data['game'] as String;
    final profile = data['profile'] as String;
    final categories = Set<String>.from(data['categories']);
    final filters = ContentFilters.restore(data);
    final teams = List<String>.from(data['teams']);
    final players = [
      for (final roster in data['players']) List<String>.from(roster),
    ];
    final first = data['first'] as int;
    final attempt = data['attempt'] as RowData?;
    void checkpoint(RowData state) =>
        journal?.save({...data, 'attempt': state});
    if (title == 'Wordplay') {
      final game = attempt == null
          ? MatchGame(
              widget.deck,
              categories,
              profile,
              first: first,
              filters: filters,
            )
          : MatchGame.restore(widget.deck, attempt);
      checkpoint(game.checkpoint());
      return TableGame(
        game: game,
        teams: teams,
        players: players,
        onExit: () => nav.pop(),
        checkpoint: checkpoint,
        onFinish: (_) => journal?.clear(),
      );
    }
    if (!widget.catalog.ready(
      title,
      profile,
      categories: categories,
      filters: filters,
    ))
      throw const FormatException('Unavailable game');
    final table = SessionTable(
      session: Session(
        game: title,
        profile: profile,
        teams: teams,
        players: players,
        first: first,
        cards: widget.catalog.draw(
          title,
          profile,
          categories: categories,
          filters: filters,
        ),
        seen: (card) {
          widget.catalog.mark(card);
          journal?.recordReveals();
        },
        finish: (_) => journal?.clear(),
        resume: attempt,
        checkpoint: checkpoint,
      ),
    );
    journal?.save(data);
    return table;
  }

  void openTable(NavigatorState nav, Widget table, {bool replace = false}) {
    final route = MaterialPageRoute<void>(builder: (_) => table);
    final result = replace
        ? nav.pushReplacement<void, void>(route)
        : nav.push<void>(route);
    result.then((_) {
      if (journal?.pending != null) journal?.clear();
    });
  }

  void resume(BuildContext context) {
    if (!offer) return;
    final nav = Navigator.of(context);
    final data = journal!.pending!;
    try {
      journal!.validate();
      journal!.restoreHistory();
      final table = data['mode'] == 'tournament'
          ? TournamentFlow(
              deck: widget.deck,
              catalog: widget.catalog,
              recovery: journal,
              restored: data,
            )
          : single(nav, data);
      setState(() => offer = false);
      openTable(nav, table);
    } catch (_) {
      setState(() => invalid = true);
    }
  }

  Widget recoveryPage(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.history_rounded, size: 54),
              const SizedBox(height: 16),
              Text(
                invalid
                    ? 'Η αποθήκευση δεν μπορεί να ανοίξει'
                    : 'Η παρτίδα σου σε περιμένει',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              if (!invalid) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Κρατήσαμε το κλειδωμένο σκορ. Η ανολοκλήρωτη προσπάθεια ξεκινά ξανά. Για LAN συνδέστε ξανά τις συσκευές.',
                    textAlign: TextAlign.center,
                  ),
                ),
                const LanMenu(stretch: true),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('resume-match'),
                  onPressed: () => resume(context),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Συνέχεια παρτίδας'),
                ),
              ],
              TextButton(
                onPressed: () async {
                  final discard = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Διαγραφή αποθηκευμένης παρτίδας;'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Άκυρο'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Διαγραφή'),
                        ),
                      ],
                    ),
                  );
                  if (discard == true && mounted) {
                    journal!.clear();
                    setState(() => offer = false);
                  }
                },
                child: const Text('Εγκατάλειψη παρτίδας'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void select(BuildContext context, GameInfo info) {
    final nav = Navigator.of(context);
    final bank = widget.catalog;
    final wordplay = info.title == 'Wordplay';
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Lobby(
          deck: widget.deck,
          catalog: wordplay ? null : bank,
          info: wordplay ? null : info,
          onFilteredStart: (categories, profile, teams, players, filters) {
            openTable(
              nav,
              single(nav, {
                'mode': 'single',
                'game': info.title,
                'profile': profile,
                'categories': categories.toList(),
                ...filters.snapshot(),
                'teams': teams,
                'players': players,
                'first': Random().nextInt(2),
              }),
              replace: true,
            );
          },
        ),
      ),
    );
  }

  ThemeData theme(Brightness b) {
    final dark = b == Brightness.dark;
    return ThemeData(
      brightness: b,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: const Color(0xff6331c6),
            brightness: b,
          ).copyWith(
            primary: Color(dark ? 0xffcbb3ff : 0xff6331c6),
            onPrimary: Color(dark ? 0xff2e145c : 0xffffffff),
            surface: Color(dark ? 0xff241e36 : 0xffffffff),
            onSurface: Color(dark ? 0xfffaf8ff : 0xff1c152b),
            onSurfaceVariant: Color(dark ? 0xffd0c8e3 : 0xff524960),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: Color(dark ? 0xff120e21 : 0xfff7f5fc),
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Color(dark ? 0xff241e36 : 0xffffffff),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Color(dark ? 0xff302943 : 0xfff3effc),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      scaffoldBackgroundColor: Color(dark ? 0xff120e21 : 0xfff7f5fc),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff6331c6),
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: ThemeData(brightness: b).textTheme.labelLarge?.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsScope(
    controller: settings,
    child: ListenableBuilder(
      listenable: settings,
      builder: (context, _) => _buildApp(),
    ),
  );

  Widget _buildApp() => MaterialApp(
    title: 'Party Battle',
    debugShowCheckedModeBanner: false,
    locale: const Locale('el'),
    supportedLocales: const [Locale('el')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    themeMode: settings.value.theme,
    builder: (context, child) => journal == null
        ? child!
        : ListenableBuilder(
            listenable: Listenable.merge([journal!.failed, journal!.saving]),
            builder: (context, _) => Column(
              children: [
                if (journal!.failed.value || journal!.incompatible)
                  Material(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: SafeArea(
                      bottom: false,
                      child: Text(
                        journal!.failed.value
                            ? 'Αποθήκευση μη διαθέσιμη. Η πρόοδος μπορεί να χαθεί.'
                            : 'Η παλιά παρτίδα δεν ταιριάζει στην έκδοση των καρτών.',
                      ),
                    ),
                  ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExcludeSemantics(
                        excluding: journal!.saving.value,
                        child: child!,
                      ),
                      if (journal!.saving.value)
                        const Material(
                          key: Key('saving-match'),
                          child: Center(child: Text('Αποθήκευση…')),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
    home: offer
        ? Builder(builder: recoveryPage)
        : GameGallery(
            available: (game) =>
                game == 'Wordplay' ||
                catalogProfiles.any((p) => widget.catalog.ready(game, p)),
            select: select,
            tournament: (context) => openTable(
              Navigator.of(context),
              TournamentFlow(
                deck: widget.deck,
                catalog: widget.catalog,
                recovery: journal,
              ),
            ),
          ),
  );
}

enum _Stage { handoff, ready, countdown, playing, review, result }

const _labels = {
  Outcome.correct: 'Σωστό',
  Outcome.pass: 'Πάσο',
  Outcome.violation: 'Παράβαση',
  Outcome.timeout: 'Λήξη',
};

class TableGame extends StatefulWidget {
  const TableGame({
    super.key,
    required this.game,
    required this.teams,
    required this.players,
    required this.onExit,
    this.onFinish,
    this.checkpoint,
  });
  final MatchGame game;
  final List<String> teams;
  final List<List<String>> players;
  final VoidCallback onExit;
  final void Function(List<int>)? onFinish;
  final void Function(RowData)? checkpoint;
  @override
  State<TableGame> createState() => _TableGameState();
}

class _TableGameState extends State<TableGame> with WidgetsBindingObserver {
  MatchGame get g => widget.game;
  _Stage phase = _Stage.handoff;
  int level = 2, count = 3;
  final watch = clock.stopwatch();
  Timer? timer;
  bool hidden = false;
  bool confirming = false;
  final powerStart = GlobalKey<PowerStartState>();
  final changes = <int, Outcome>{};
  final approvals = <int>{};
  bool split = false;
  bool get canLock => changes.isEmpty || split || approvals.length == 2;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    timer?.cancel();
    watch.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause();
  }

  void pause() {
    if (hidden || phase == _Stage.result) return;
    watch.stop();
    setState(() => hidden = true);
  }

  void begin() {
    if (phase != _Stage.ready || hidden) return;
    timer?.cancel();
    watch
      ..reset()
      ..start();
    setState(() {
      phase = _Stage.countdown;
      count = 3;
    });
    widget.checkpoint?.call(g.checkpoint());
    timer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => syncTime(),
    );
  }

  void syncTime([Outcome? action, WordCard? displayed]) {
    if (phase != _Stage.countdown && phase != _Stage.playing) return;
    if (action != null && !identical(displayed, g.current)) return;
    if (hidden) return;
    final sec = watch.elapsed.inSeconds;
    if (sec < 3) {
      if (count != 3 - sec) setState(() => count = 3 - sec);
      return;
    }
    final before = g.remaining;
    final started = phase == _Stage.countdown;
    if (started) {
      g.start(level);
      phase = _Stage.playing;
    }
    g.tick(sec - 3);
    if (g.playing && action != null) {
      g.mark(action);
      final cue = switch (action) {
        Outcome.correct => GameCue.correct,
        Outcome.violation => GameCue.wrong,
        _ => null,
      };
      if (cue != null) playCue(context, cue);
    }
    if (!g.playing) {
      playCue(context, GameCue.timeout);
    } else if (before > 5 && g.remaining <= 5) {
      playCue(context, GameCue.warning);
    }
    if (started || action != null || !g.playing)
      widget.checkpoint?.call(g.checkpoint());
    if (!g.playing) {
      watch.stop();
      timer?.cancel();
      phase = _Stage.review;
    }
    if (started || before != g.remaining || action != null || !g.playing)
      setState(() {});
  }

  void disagree() => setState(() {
    changes.removeWhere((_, outcome) => outcome == Outcome.correct);
    approvals.clear();
    split = true;
  });

  void confirm() {
    if (hidden || phase != _Stage.review || !canLock) return;
    for (final e in changes.entries) {
      g.correct(e.key, e.value);
    }
    changes.clear();
    approvals.clear();
    split = false;
    final bonus =
        TournamentScope.maybeOf(context)?.settle(g.turn, g.team, g.points) ?? 0;
    g.confirm(bonus: bonus);
    setState(() {
      phase = g.finished ? _Stage.result : _Stage.handoff;
      level = 2;
    });
    if (g.finished) {
      widget.onFinish?.call(g.scores);
    } else {
      widget.checkpoint?.call(g.checkpoint());
    }
  }

  Widget title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w900,
      letterSpacing: -.8,
    ),
  );
  Widget note(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 16,
      height: 1.4,
      fontWeight: FontWeight.w600,
    ),
  );
  Widget action(String label, VoidCallback? fn) =>
      FilledButton(onPressed: fn, child: Text(label));
  Widget sheet(List<Widget> children) => Center(
    child: SingleChildScrollView(
      key: ValueKey(phase),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const HostButton(), ...children]
            .map(
              (w) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: w,
              ),
            )
            .toList(),
      ),
    ),
  );
  Widget scores() => Row(
    children: [
      for (int i = 0; i < 2; i++)
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [note(widget.teams[i]), title('${g.scores[i]}')],
              ),
            ),
          ),
        ),
    ],
  );
  Widget pauseScreen() => sheet([
    const Icon(Icons.lock_outline, size: 48),
    title('Σε παύση'),
    note('Επίστρεψε το κινητό στον παίκτη.'),
    const SecretCardWarning(game: 'Wordplay'),
    action('Συνέχεια', () {
      setState(() => hidden = false);
      if (phase == _Stage.playing || phase == _Stage.countdown) watch.start();
    }),
  ]);

  Widget board() {
    if (phase == _Stage.result) {
      final diff = g.scores[0] - g.scores[1];
      return sheet([
        const Icon(
          Icons.emoji_events_rounded,
          size: 82,
          color: Color(0xffefac28),
        ),
        note('WORDPLAY  /  ΤΕΛΙΚΟ ΣΚΟΡ'),
        title(
          diff == 0 ? 'Ισοπαλία!' : 'Νίκη • ${widget.teams[diff > 0 ? 0 : 1]}',
        ),
        scores(),
        action('Νέα παρτίδα', widget.onExit),
      ]);
    }
    final team = widget.teams[g.team];
    final player = widget.players[g.team][g.turn ~/ 2];
    switch (phase) {
      case _Stage.handoff:
        return sheet([
          note('WORDPLAY   •   ${g.turn + 1} / 4'),
          scores(),
          const Icon(Icons.phone_iphone_rounded, size: 60),
          note('Δώσε το κινητό στον παίκτη'),
          title(player),
          note(team),
          action('Έτοιμος', () => setState(() => phase = _Stage.ready)),
          TextButton(
            onPressed: exit,
            child: const Text('Έξοδος από την παρτίδα'),
          ),
        ]);
      case _Stage.ready:
        return sheet([
          note('$team  •  $player'),
          title('Διάλεξε επίπεδο'),
          for (int i = 1; i <= 3; i++)
            ChoiceChip(
              showCheckmark: true,
              label: Text(
                "${['Easy', 'Medium', 'Hard'][i - 1]}   ·   ${2 * i + 1} απαγορεύσεις   ·   +$i",
              ),
              selected: level == i,
              onSelected: (_) => setState(() => level = i),
            ),
          note(
            '60″  •  Από το τρίτο πάσο −3″ κάθε φορά.\nΜόνο εσύ και ο κριτής βλέπετε την κάρτα.',
          ),
          const SecretCardWarning(game: 'Wordplay'),
          PowerStart(
            key: powerStart,
            attempt: g.turn,
            teams: [g.team],
            onStart: begin,
          ),
        ]);
      case _Stage.countdown:
        return RoundTimer(seconds: count, showSecondsMark: false);
      case _Stage.playing:
        return playing();
      case _Stage.review:
        final proposed = [
          for (int i = 0; i < g.entries.length; i++)
            changes[i] ?? g.entries[i].outcome,
        ];
        return sheet([
          note(team),
          title('Ανασκόπηση'),
          note(
            "+${proposed.where((e) => e == Outcome.correct).length * level} πόντοι   •   ${g.passes} πάσο",
          ),
          note('Ο κριτής μπορεί να αλλάξει το αποτέλεσμα κάθε κάρτας.'),
          for (int i = 0; i < g.entries.length; i++)
            Row(
              children: [
                Expanded(child: Text(g.entries[i].card.target)),
                DropdownButton<Outcome>(
                  value: proposed[i],
                  items: [
                    for (final o in Outcome.values)
                      if (o != Outcome.timeout || g.entries[i].outcome == o)
                        DropdownMenuItem(value: o, child: Text(_labels[o]!)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      approvals.clear();
                      split = false;
                      if (v == g.entries[i].outcome) {
                        changes.remove(i);
                      } else {
                        changes[i] = v;
                      }
                    });
                  },
                ),
              ],
            ),
          if (split)
            NoAgreement(settled: true, onPressed: disagree)
          else if (changes.isNotEmpty) ...[
            note(
              'Οι διορθώσεις αλλάζουν μόνο τους πόντους. Απαιτείται συμφωνία των αρχηγών.',
            ),
            for (int i = 0; i < 2; i++)
              CheckboxListTile(
                value: approvals.contains(i),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    approvals.add(i);
                  } else {
                    approvals.remove(i);
                  }
                }),
                title: Text(widget.teams[i]),
              ),
            NoAgreement(settled: false, onPressed: disagree),
          ],
          action('Κλείδωμα σκορ', canLock ? confirm : null),
        ]);
      case _Stage.result:
        throw StateError('Result already rendered');
    }
  }

  Future<void> exit() async {
    if (confirming) return;
    final wasHidden = hidden;
    pause();
    setState(() => confirming = true);
    final inTournament = TournamentScope.maybeOf(context) != null;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(inTournament ? 'Τέλος τουρνουά;' : 'Τέλος παρτίδας;'),
        content: Text(
          inTournament
              ? 'Η έξοδος τερματίζει ολόκληρο το τουρνουά και χάνεται η πρόοδός του.'
              : 'Το σκορ θα χαθεί.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Άκυρο'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Έξοδος'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (leave == true) {
      widget.onExit();
    } else {
      setState(() {
        confirming = false;
        hidden = wasHidden;
      });
      if (!hidden && (phase == _Stage.playing || phase == _Stage.countdown)) {
        watch.start();
      }
    }
  }

  Widget playing() {
    final c = g.current!;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.teams[g.team],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              Flexible(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RoundTimer(seconds: g.remaining),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: note('+${g.points}'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: g.remaining / 60,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            color: g.remaining <= 10
                ? Colors.deepOrange
                : const Color(0xff9865ed),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                key: ValueKey(c.target),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xff241e36),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xffbd9bff),
                          width: 2,
                        ),
                      ),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white),
                        child: Column(
                          children: [
                            Text(
                              categoryLabels[c.category] ?? c.category,
                              style: const TextStyle(
                                color: Color(0xffbd9bff),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              c.target,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 28,
                                height: 1.12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (c.sense != null) Text(c.sense!),
                            const Divider(height: 14, color: Color(0xff534868)),
                            const Text(
                              'ΜΗΝ ΠΕΙΣ',
                              style: TextStyle(
                                color: Color(0xffff9bcd),
                                letterSpacing: 2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final word in c.forbidden)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: const Color(0xff403653),
                                    ),
                                    child: Text(
                                      word,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 17,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (lan.localJudgeAllowed)
            JudgePanel(
              card: c.target,
              turn: (g, g.turn),
              compact: true,
              words: [c.target, ...c.forbidden],
              seconds: g.remaining,
            ),
          action('Σωστό', () => syncTime(Outcome.correct, c)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => syncTime(Outcome.pass, c),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  child: Text(g.passes < 2 ? 'Πάσο' : 'Πάσο −3″'),
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => syncTime(Outcome.violation, c),
                  child: const Text('Παράβαση'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = !hidden && phase == _Stage.playing ? g.current : null;
    final secret = card == null
        ? null
        : [
            card.target,
            if (card.sense != null) card.sense!,
            'Μην πεις • ${card.forbidden.join(' • ')}',
          ].join('\n');
    return LanFrame(
      game: 'Wordplay',
      phase: phase.name,
      round: phase == _Stage.result
          ? null
          : "${g.turn + 1} / ${attemptCount('Wordplay')}",
      revision: (g.turn, g.entries.length, level),
      teams: widget.teams,
      scores: g.scores,
      active: phase == _Stage.result ? null : g.team,
      player: phase == _Stage.result
          ? null
          : widget.players[g.team][g.turn ~/ 2],
      seconds: switch (phase) {
        _Stage.countdown => count,
        _Stage.playing => g.remaining,
        _ => null,
      },
      secret: secret,
      judgeSecret: secret,
      judgeWords: card == null ? null : [card.target, ...card.forbidden],
      paused: hidden,
      onDisconnect: pause,
      actions: {
        if (!hidden && phase == _Stage.handoff)
          'Έτοιμος': () => setState(() => phase = _Stage.ready),
        if (!hidden && phase == _Stage.ready) ...{
          for (int i = 1; i <= 3; i++)
            ['Easy', 'Medium', 'Hard'][i - 1]: () => setState(() => level = i),
          'Έναρξη': () => powerStart.currentState?.start(),
        },
        if (card != null) ...{
          'Σωστό': () => syncTime(Outcome.correct, card),
          'Πάσο': () => syncTime(Outcome.pass, card),
        },
      },
      judgeActions: {
        if (card != null) 'Παράβαση': () => syncTime(Outcome.violation, card),
        if (!hidden && phase == _Stage.review && canLock)
          'Κλείδωμα σκορ': confirm,
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!hidden || JudgePanel.awaitingPermission)
                    Offstage(
                      offstage: hidden,
                      child: TickerMode(enabled: !hidden, child: board()),
                    ),
                  if (hidden) pauseScreen(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
