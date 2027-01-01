import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'lan/bridge.dart';
import 'lan/screens.dart';

import 'catalog.dart';
import 'game.dart';
import 'game_art.dart';
import 'recovery.dart';
import 'hub.dart';
import 'lobby.dart'
    show ContentFilterControls, SetupGameBadge, SetupHero, SetupProgress;
import 'main.dart' show TableGame;
import 'session.dart';
import 'settings.dart';
import 'team_symbol.dart';
import 'tournament.dart';

enum _Page { games, content, roster, briefing, table, recap, finalScore }

typedef _Coverage = ({int total, int fresh, bool ready, bool repeats});
typedef _Result = ({String game, List<int> scores, List<int> points});

class TournamentFlow extends StatefulWidget {
  const TournamentFlow({
    super.key,
    required this.deck,
    required this.catalog,
    this.recovery,
    this.restored,
  });
  final Recovery? recovery;
  final RowData? restored;

  final Deck deck;
  final Catalog catalog;

  @override
  State<TournamentFlow> createState() => _TournamentFlowState();
}

class _TournamentFlowState extends State<TournamentFlow> {
  static const _accents = [Color(0xffbd9bff), Color(0xff66e5c2)];
  static const _teamLetters = ['Α', 'Β'];
  static const _defaultTeams = ['Αστέρια', 'Κεραυνοί'];

  _Page page = _Page.games;
  String profile = 'Standard';
  final categories = {...catalogCategories};
  ContentFilters filters = const ContentFilters();
  final selection = <String>[];
  final teams = [..._defaultTeams];
  final symbols = [...defaultTeamSymbols];
  final players = List.generate(
    2,
    (team) => [
      for (var player = 1; player <= 2; player++)
        'Παίκτης ${_teamLetters[team]}$player',
    ],
  );
  final optIns = [false, false];
  final results = <_Result>[];
  Tournament? tournament;
  Widget? table;
  bool confirmingExit = false;
  RowData? attempt;
  List<List<String>>? gameRoster;

  @override
  void initState() {
    super.initState();
    final data = widget.restored;
    if (data == null) return;
    final current = Recovery.restoreTournament(data);
    tournament = current;
    selection.addAll(current.games);
    profile = current.profile;
    final savedCategories = data['categories'] as List?;
    if (savedCategories != null) {
      categories
        ..clear()
        ..addAll(savedCategories.cast<String>());
    }
    filters = ContentFilters.restore(data);
    teams.setAll(0, current.teams);
    players.setAll(0, current.players.map((p) => List<String>.of(p)));
    optIns.setAll(0, List<bool>.from(data['optIns']));
    for (final result in data['results']) {
      results.add((
        game: result['game'] as String,
        scores: List<int>.from(result['scores']),
        points: List<int>.from(result['points']),
      ));
    }
    page = _Page.values.byName(data['page']);
    if (page == _Page.table) {
      gameRoster = [
        for (final roster in data['roster']) List<String>.from(roster),
      ];
      attempt = data['attempt'] as RowData?;
      buildTable();
    }
  }

  void save([RowData? locked]) {
    if (widget.recovery == null || tournament == null) return;
    if (tournament!.finished) {
      widget.recovery!.clear();
      return;
    }
    if (locked != null) attempt = locked;
    widget.recovery!.save({
      'mode': 'tournament',
      'page': page.name,
      'tournament': tournament!.snapshot(),
      'optIns': optIns,
      'categories': categories.toList(),
      ...filters.snapshot(),
      'results': [
        for (final r in results)
          {'game': r.game, 'scores': r.scores, 'points': r.points},
      ],
      if (page == _Page.table) ...{'roster': gameRoster, 'attempt': attempt},
    });
  }

  _Coverage coverage(String game) {
    final catalog = widget.catalog;
    if (game == 'Wordplay') {
      final total = widget.deck.available(categories, filters: filters);
      final fresh = widget.deck.fresh(categories, filters: filters);
      return (
        total: total,
        fresh: fresh,
        ready: total >= 36,
        repeats: fresh < 36,
      );
    }
    return (
      total: catalog.count(
        game,
        profile,
        categories: categories,
        filters: filters,
      ),
      fresh: catalog.fresh(
        game,
        profile,
        categories: categories,
        filters: filters,
      ),
      ready: catalog.ready(
        game,
        profile,
        categories: categories,
        filters: filters,
      ),
      repeats: !catalog.ready(
        game,
        profile,
        categories: categories,
        filters: filters,
        freshOnly: true,
      ),
    );
  }

  bool namesValid(List<String> labels) {
    final names = labels.map((label) => label.trim().toLowerCase()).toSet();
    return !names.contains('') && names.length == labels.length;
  }

  void go(_Page target) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => page = target);
    if (target == _Page.table ||
        target == _Page.briefing ||
        target == _Page.recap)
      save();
  }

  void previous() {
    switch (page) {
      case _Page.content:
        go(_Page.games);
      case _Page.roster:
        go(_Page.content);
      case _Page.games:
      case _Page.finalScore:
        Navigator.pop(context);
      default:
        exitTournament();
    }
  }

  Future<void> exitTournament() async {
    if (confirmingExit) return;
    confirmingExit = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Έξοδος από το τουρνουά;'),
        content: const Text('Η πρόοδος και η βαθμολογία θα χαθούν.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Συνέχεια τουρνουά'),
          ),
          TextButton(
            key: const Key('tournament-confirm-exit'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Έξοδος'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    confirmingExit = false;
    if (leave == true) Navigator.pop(context);
  }

  Future<void> reviewContent(Map<String, _Coverage> totals) async {
    final repeats = totals.entries
        .where((entry) => entry.value.repeats)
        .map((entry) => entry.key);
    if (repeats.isNotEmpty) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Πιθανές επαναλήψεις'),
          content: Text(
            'Μπορεί να εμφανιστούν ξανά κάρτες στα εξής παιχνίδια: '
            '${repeats.join(', ')}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Πίσω'),
            ),
            FilledButton(
              key: const Key('tournament-accept-repeats'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Αποδοχή'),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
    }
    go(_Page.roster);
  }

  void createTournament() {
    tournament = Tournament(
      games: List.of(selection),
      profile: profile,
      teams: [
        for (var team = 0; team < 2; team++)
          teamLabel(symbols[team], teams[team]),
      ],
      players: [
        for (final roster in players)
          roster.map((label) => label.trim()).toList(),
      ],
      first: Random().nextInt(2),
    );
    go(_Page.briefing);
  }

  void beginGame() {
    final current = tournament!;
    current.begin(List.of(optIns));
    gameRoster = current.rotatedPlayers;
    attempt = null;
    buildTable();
    go(_Page.table);
  }

  void buildTable() {
    final current = tournament!;
    final key = ValueKey(current.index);
    final roster = gameRoster!;
    table = TournamentScope(
      tournament: current,
      child: current.game == 'Wordplay'
          ? PopScope(
              canPop: false,
              onPopInvokedWithResult: (popped, _) {
                if (!popped) exitTournament();
              },
              child: TableGame(
                key: key,
                checkpoint: save,
                game: attempt != null
                    ? MatchGame.restore(widget.deck, attempt!)
                    : MatchGame(
                        widget.deck,
                        categories,
                        filters: filters,
                        current.profile,
                        first: current.first,
                      ),
                teams: current.teams,
                players: roster,
                onExit: () => Navigator.pop(context),
                onFinish: completeGame,
              ),
            )
          : SessionTable(
              key: key,
              session: Session(
                game: current.game,
                profile: current.profile,
                teams: current.teams,
                players: roster,
                first: current.first,
                cards: widget.catalog.draw(
                  current.game,
                  current.profile,
                  categories: categories,
                  filters: filters,
                ),
                resume: attempt,
                checkpoint: save,
                seen: (card) {
                  widget.catalog.mark(card);
                  save();
                },
                finish: completeGame,
              ),
            ),
    );
  }

  void completeGame(List<int> localScores) {
    if (!mounted || page != _Page.table) return;
    final current = tournament!;
    final prior = List<int>.of(current.standings);
    current.complete(localScores);
    if (current.cards.contains(true)) playCue(context, GameCue.reward);
    results.add((
      game: current.game,
      scores: List.of(localScores),
      points: [for (var i = 0; i < 2; i++) current.standings[i] - prior[i]],
    ));
    table = null;
    go(_Page.recap);
  }

  void nextGame() {
    final current = tournament!;
    if (current.last) {
      go(_Page.finalScore);
      return;
    }
    current.advance();
    optIns.fillRange(0, 2, false);
    go(_Page.briefing);
  }

  void restart() {
    selection.clear();
    results.clear();
    profile = 'Standard';
    tournament = null;
    optIns.fillRange(0, 2, false);
    teams.setAll(0, _defaultTeams);
    symbols.setAll(0, defaultTeamSymbols);
    for (var team = 0; team < 2; team++) {
      players[team]
        ..clear()
        ..addAll([
          for (var player = 1; player <= 2; player++)
            'Παίκτης ${_teamLetters[team]}$player',
        ]);
    }
    go(_Page.games);
  }

  Widget hero(String title, String subtitle, Widget art) =>
      SetupHero(title: title, subtitle: subtitle, art: art);

  Widget heroIcon(IconData icon) =>
      Icon(icon, size: 32, color: const Color(0xffffca58));

  GameInfo gameInfo(String name) =>
      games.firstWhere((game) => game.title == name);

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
    ),
  );

  Widget gameTile(GameInfo game) {
    final order = selection.indexOf(game.title);
    final compatibleProfiles = [
      for (final option in catalogProfiles)
        if (game.title == 'Wordplay'
            ? widget.deck.available(catalogCategories) >= 36
            : widget.catalog.ready(game.title, option))
          option,
    ];
    final available = compatibleProfiles.isNotEmpty;
    final canSelect = order >= 0 || (available && selection.length < 5);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: Key('tournament-select-${game.title}'),
        enabled: canSelect,
        selected: order >= 0,
        selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
        leading: SetupGameBadge(game: game),
        title: Text(
          game.title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          compatibleProfiles.contains(profile)
              ? game.subtitle
              : available
              ? 'Διαθέσιμο με ${compatibleProfiles.join(' ή ')}.'
              : 'Ανεπαρκές υλικό για τις κοινές κατηγορίες.',
        ),
        trailing: order >= 0
            ? CircleAvatar(
                radius: 14,
                backgroundColor: game.color,
                foregroundColor: const Color(0xff241e36),
                child: Text('${order + 1}'),
              )
            : Icon(available ? Icons.add : Icons.lock_outline),
        onTap: canSelect
            ? () => setState(() {
                if (order < 0) {
                  selection.add(game.title);
                } else {
                  selection.removeAt(order);
                }
              })
            : null,
      ),
    );
  }

  List<Widget> gameSelection() => [
    hero(
      'Διάλεξε παιχνίδια',
      '3–5 διαφορετικά παιχνίδια στη σειρά επιλογής.',
      const TournamentArt(size: 92),
    ),
    heading('${selection.length} / 5 επιλεγμένα'),
    for (final game in games) gameTile(game),
  ];

  List<Widget> contentSetup(Map<String, _Coverage> totals) => [
    hero(
      'Κοινό προφίλ',
      'Ένα προφίλ για όλα τα παιχνίδια.',
      heroIcon(Icons.tune_rounded),
    ),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      children: [
        for (final option in catalogProfiles)
          ChoiceChip(
            label: Text(option),
            selected: profile == option,
            onSelected: (_) => setState(() => profile = option),
          ),
      ],
    ),
    heading('Κοινές κατηγορίες'),
    ContentFilterControls(
      categories: catalogCategoryOptions,
      selected: categories,
      filters: filters,
      onCategory: (name, value) => setState(() {
        if (value) {
          categories.add(name);
        } else {
          categories.remove(name);
        }
      }),
      onFilters: (value) => setState(() => filters = value),
    ),
    heading('Επάρκεια καρτών'),
    for (final name in selection)
      Card(
        child: ListTile(
          leading: SetupGameBadge(game: gameInfo(name)),
          title: Text(name),
          subtitle: Text(
            '${totals[name]!.total} κάρτες · ${totals[name]!.fresh} νέες'
            '${totals[name]!.ready ? '' : '\n${filterHint(name)}'}',
          ),
          trailing: Icon(
            !totals[name]!.ready
                ? Icons.block_outlined
                : totals[name]!.repeats
                ? Icons.history
                : Icons.check_circle_outline,
          ),
        ),
      ),
  ];

  String filterHint(String game) =>
      game == 'Popular Answer' && categories.length >= 3
      ? popularAnswerFilterHint
      : 'Ανεπαρκές υλικό με αυτές τις επιλογές.';

  Widget nameField({
    required String id,
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
  }) => TextFormField(
    key: Key(id),
    initialValue: value,
    maxLength: 22,
    decoration: InputDecoration(labelText: label, counterText: ''),
    onChanged: (text) => setState(() => onChanged(text)),
  );

  Widget rosterCard(int team) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          nameField(
            id: 'tournament-team-$team',
            label: 'Ομάδα ${_teamLetters[team]}',
            value: teams[team],
            onChanged: (text) => teams[team] = text,
          ),
          const SizedBox(height: 8),
          TeamSymbolPicker(
            id: 'tournament-team-$team',
            team: team,
            symbols: symbols,
            onChanged: (symbol) => setState(() => symbols[team] = symbol),
          ),
          for (final (index, name) in players[team].indexed)
            nameField(
              id: 'tournament-player-$team-$index',
              label: 'Παίκτης ${index + 1}',
              value: name,
              onChanged: (text) => players[team][index] = text,
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton.icon(
                key: Key('tournament-add-$team'),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Προσθήκη παίκτη'),
                onPressed: players[team].length == 6
                    ? null
                    : () => setState(() {
                        players[team].add(
                          'Παίκτης ${_teamLetters[team]}${players[team].length + 1}',
                        );
                      }),
              ),
              IconButton(
                tooltip: 'Αφαίρεση τελευταίου παίκτη',
                onPressed: players[team].length == 2
                    ? null
                    : () => setState(() => players[team].removeLast()),
                icon: const Icon(Icons.person_remove_outlined),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  List<Widget> rosterSetup(bool valid) => [
    hero(
      'Οι ομάδες σας',
      '2–6 παίκτες ανά ομάδα, με τη σειρά που θα παίξουν.',
      heroIcon(Icons.groups_outlined),
    ),
    const SizedBox(height: 12),
    for (var team = 0; team < 2; team++) rosterCard(team),
    if (!valid)
      const Text(
        'Συμπλήρωσε διαφορετικά ονόματα ομάδων και μοναδικά ονόματα μέσα σε κάθε ομάδα.',
      ),
  ];

  Widget scoreCard(int team, String subtitle, int score) {
    final current = tournament!;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _accents[team],
          foregroundColor: const Color(0xff241e36),
          child: Text(_teamLetters[team]),
        ),
        title: Text(current.teams[team]),
        subtitle: Text(subtitle),
        trailing: Text(
          '$score',
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  List<Widget> standings() => [
    heading('Βαθμολογία τουρνουά'),
    for (var team = 0; team < 2; team++)
      scoreCard(team, 'Βαθμοί τουρνουά', tournament!.standings[team]),
  ];

  List<Widget> briefing() {
    final current = tournament!;
    return [
      hero(
        current.game,
        'Παιχνίδι ${current.index + 1} / ${current.games.length}'
        '\nΞεκινά η ομάδα ${current.teams[current.first]}',
        SetupGameBadge(game: gameInfo(current.game)),
      ),
      TextButton.icon(
        onPressed: () => showGameRules(context, game: gameInfo(current.game)),
        icon: const Icon(Icons.help_outline_rounded),
        label: const Text('Πώς παίζεται'),
      ),
      if (!current.last) ...[
        heading('Προαιρετικό Contract'),
        const Text(
          'Σκόραρε σε δύο διαφορετικές προσπάθειες για να κερδίσεις μία Power Card στο επόμενο παιχνίδι.',
        ),
        for (var team = 0; team < 2; team++)
          SwitchListTile(
            key: Key('tournament-contract-$team'),
            title: Text(current.teams[team]),
            subtitle: const Text('Ανάληψη Contract'),
            value: optIns[team],
            onChanged: (value) {
              setState(() => optIns[team] = value);
              save();
            },
          ),
        if (optIns[0] != optIns[1])
          Text(
            'Μόνο η ομάδα «${current.teams[optIns[0] ? 0 : 1]}» '
            'διεκδικεί Power Card για το επόμενο παιχνίδι. '
            'Η αποτυχία στο Contract δεν έχει ποινή.',
            key: const Key('tournament-contract-asymmetry'),
          ),
      ],
      ...standings(),
      const Text('Νίκη +3 · Ισοπαλία +1 · Ήττα 0'),
      if (current.cards.any((card) => card)) ...[
        heading('Power Cards'),
        for (var team = 0; team < 2; team++)
          if (current.cards[team])
            Card(
              child: ListTile(
                leading: const Icon(Icons.bolt_rounded),
                title: Text(current.teams[team]),
                subtitle: const Text(
                  'Έξτρα πόντος αν σκοράρεις στην προσπάθεια που θα τη χρησιμοποιήσεις.',
                ),
              ),
            ),
      ],
    ];
  }

  String winner(List<int> scores) => scores[0] == scores[1]
      ? 'Ισοπαλία'
      : 'Νίκη • ${tournament!.teams[scores[0] > scores[1] ? 0 : 1]}';

  List<Widget> recap() {
    final current = tournament!;
    final result = results.last;
    return [
      hero(
        winner(result.scores),
        result.game,
        SetupGameBadge(game: gameInfo(result.game)),
      ),
      heading('Τοπικό σκορ'),
      for (var team = 0; team < 2; team++)
        scoreCard(
          team,
          '+${result.points[team]} ${result.points[team] == 1 ? 'βαθμός' : 'βαθμοί'} τουρνουά',
          result.scores[team],
        ),
      if (optIns.any((accepted) => accepted)) ...[
        heading('Αποτελέσματα Contract'),
        for (var team = 0; team < 2; team++)
          if (optIns[team])
            ListTile(
              leading: Icon(
                current.cards[team] ? Icons.bolt_rounded : Icons.flag_outlined,
              ),
              title: Text(current.teams[team]),
              subtitle: Text(
                current.cards[team]
                    ? 'Κέρδισε Power Card για το επόμενο παιχνίδι.'
                    : 'Το Contract δεν ολοκληρώθηκε. '
                          '${current.progress[team]} / 2 προσπάθειες με σκορ.',
              ),
            ),
      ],
      ...standings(),
    ];
  }

  List<Widget> finalScore() {
    final current = tournament!;
    final tied = current.standings[0] == current.standings[1];
    return [
      hero(
        tied ? 'Κοινή νίκη!' : winner(current.standings),
        'Τελικό αποτέλεσμα · ${current.games.length} παιχνίδια',
        const TournamentArt(size: 92),
      ),
      ...standings(),
      heading('Αποτελέσματα παιχνιδιών'),
      for (final result in results)
        Card(
          child: ListTile(
            leading: SetupGameBadge(game: gameInfo(result.game)),
            title: Text(result.game),
            subtitle: Text(winner(result.scores)),
            trailing: Text(result.scores.join(' – ')),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (page == _Page.table) return table!;
    final totals = {
      if (page == _Page.content)
        for (final name in selection) name: coverage(name),
    };
    final validNames = namesValid(teams) && players.every(namesValid);
    final (
      String label,
      VoidCallback? action,
      List<Widget> content,
    ) = switch (page) {
      _Page.games => (
        'Συνέχεια',
        selection.length < 3 ? null : () => go(_Page.content),
        gameSelection(),
      ),
      _Page.content => (
        'Συνέχεια',
        categories.length >= 3 && totals.values.every((data) => data.ready)
            ? () => reviewContent(totals)
            : null,
        contentSetup(totals),
      ),
      _Page.roster => (
        'Έναρξη τουρνουά',
        validNames ? createTournament : null,
        rosterSetup(validNames),
      ),
      _Page.briefing => ('Έναρξη παιχνιδιού', beginGame, briefing()),
      _Page.recap => (
        tournament!.last ? 'Τελικά αποτελέσματα' : 'Επόμενο παιχνίδι',
        nextGame,
        recap(),
      ),
      _Page.finalScore => ('Νέο τουρνουά', restart, finalScore()),
      _Page.table => throw StateError('The game table is already active.'),
    };
    final setupStep = switch (page) {
      _Page.games => 1,
      _Page.content => 2,
      _Page.roster => 3,
      _ => null,
    };
    final canPop = page == _Page.games || page == _Page.finalScore;
    final active = page == _Page.briefing || page == _Page.recap;
    return LanFrame(
      game: 'Τουρνουά',
      phase: page.name,
      revision: tournament?.index,
      teams: tournament?.teams ?? const [],
      scores: tournament?.standings ?? const [],
      prompt: page == _Page.briefing || page == _Page.recap
          ? tournament?.game
          : null,
      child: PopScope(
        canPop: canPop,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !canPop) previous();
        },
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Τουρνουά'),
            actions: const [HostButton()],
            leading: IconButton(
              key: const Key('tournament-exit'),
              tooltip: active ? 'Έξοδος' : 'Πίσω',
              icon: Icon(active ? Icons.close_rounded : Icons.arrow_back),
              onPressed: previous,
            ),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (setupStep != null)
                        SetupProgress(step: setupStep, total: 3),
                      Expanded(
                        child: SingleChildScrollView(
                          key: ValueKey(page),
                          padding: const EdgeInsets.only(top: 4, bottom: 12),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: content,
                          ),
                        ),
                      ),
                      if (page == _Page.roster)
                        TextButton.icon(
                          onPressed: () => showGameRules(
                            context,
                            selection: selection.map(gameInfo).toList(),
                          ),
                          icon: const Icon(Icons.help_outline_rounded),
                          label: const Text('Κανόνες επιλεγμένων παιχνιδιών'),
                        ),
                      if (page == _Page.briefing && !tournament!.last)
                        Text(
                          'Contract · ${optIns.where((enabled) => enabled).length}/2 ομάδες',
                          textAlign: TextAlign.center,
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 12),
                        child: FilledButton(
                          key: const Key('tournament-next'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                          ),
                          onPressed: action,
                          child: Text(label, textAlign: TextAlign.center),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
