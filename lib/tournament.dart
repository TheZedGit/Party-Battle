import 'package:material_ui/material_ui.dart';

import 'settings.dart';

class Tournament {
  Tournament({
    required List<String> games,
    required this.profile,
    required List<String> teams,
    required List<List<String>> players,
    required int first,
  }) : games = List.unmodifiable(games),
       teams = List.unmodifiable(teams),
       players = List.unmodifiable(players.map(List<String>.unmodifiable)),
       _initialFirst = first {
    if (games.length < 3 ||
        games.length > 5 ||
        games.any((game) => game.trim().isEmpty) ||
        games.map((game) => game.trim()).toSet().length != games.length) {
      throw ArgumentError.value(games, 'games', 'Expected 3–5 distinct titles');
    }
    if (!const {'Casual', 'Standard', 'Competitive'}.contains(profile)) {
      throw ArgumentError.value(profile, 'profile');
    }
    if (teams.length != 2 ||
        players.length != 2 ||
        players.any((roster) => roster.length < 2 || roster.length > 6) ||
        first < 0 ||
        first > 1) {
      throw ArgumentError(
        'Expected two teams, two rosters and a starting team',
      );
    }
  }

  final List<String> games;
  final String profile;
  final List<String> teams;
  final List<List<String>> players;
  final int _initialFirst;
  final List<int> _standings = [0, 0];
  final List<int> _played = [0, 0];
  final Map<(int, int), bool> _choices = {};
  final Set<(int, int)> _settled = {};
  List<bool> _cards = [false, false];
  List<int> _progress = [0, 0];
  List<bool> _contracts = [false, false];
  int _index = 0;
  bool _begun = false;
  bool _completed = false;

  int get index => _index;
  String get game => games[index];
  int get first => (_initialFirst + index) % 2;
  bool get last => index == games.length - 1;
  bool get finished => last && _completed;
  List<int> get standings => List.unmodifiable(_standings);
  List<bool> get cards => List.unmodifiable(_cards);
  List<int> get progress => List.unmodifiable(_progress);
  List<bool> get contracts => List.unmodifiable(_contracts);

  List<List<String>> get rotatedPlayers => List.generate(2, (team) {
    final roster = players[team];
    final start = _played[team] % roster.length;
    return [...roster.skip(start), ...roster.take(start)];
  });

  bool get _active => _begun && !_completed;
  Map<String, dynamic> snapshot() => {
    'games': games,
    'profile': profile,
    'teams': teams,
    'players': players,
    'first': _initialFirst,
    'standings': standings,
    'played': List.of(_played),
    'index': _index,
    'begun': _begun,
    'completed': _completed,
    'cards': cards,
    'contracts': contracts,
    'progress': progress,
    'settled': [
      for (final pair in _settled) [pair.$1, pair.$2],
    ],
    'choices': [
      for (final entry in _choices.entries)
        [entry.key.$1, entry.key.$2, entry.value],
    ],
  };

  factory Tournament.restore(Map<String, dynamic> data, {int? keepAttempt}) {
    final t = Tournament(
      games: List<String>.from(data['games']),
      profile: data['profile'],
      teams: List<String>.from(data['teams']),
      players: [for (final p in data['players']) List<String>.from(p)],
      first: data['first'],
    );
    t._index = data['index'];
    t._begun = data['begun'];
    t._completed = data['completed'];
    t._standings.setAll(0, List<int>.from(data['standings']));
    t._played.setAll(0, List<int>.from(data['played']));
    t._cards = List<bool>.from(data['cards']);
    t._contracts = List<bool>.from(data['contracts']);
    t._progress = List<int>.from(data['progress']);
    for (final pair in data['settled']) {
      t._settled.add((pair[0] as int, pair[1] as int));
    }
    for (final choice in data['choices']) {
      final key = (choice[0] as int, choice[1] as int);
      if (t._settled.contains(key) || key.$1 == keepAttempt) {
        t._choices[key] = choice[2];
      } else if (!t._completed && choice[2] == true) {
        t._cards[key.$2] = true;
      }
    }
    return t;
  }

  void begin(List<bool> optIns) {
    if (_begun || _completed) return;
    if (optIns.length != 2) throw ArgumentError.value(optIns, 'optIns');
    _contracts = [for (final optIn in optIns) !last && optIn];
    _begun = true;
  }

  bool _canChoose(int attempt, int team) {
    final key = (attempt, team);
    return _active &&
        _cards[team] &&
        !_choices.containsKey(key) &&
        !_settled.contains(key);
  }

  bool commit(int attempt, int team, bool use) {
    if (!_canChoose(attempt, team)) return false;
    _choices[(attempt, team)] = use;
    if (use) _cards[team] = false;
    return true;
  }

  void cancel(int attempt) {
    if (!_active || _settled.any((key) => key.$1 == attempt)) return;
    for (var team = 0; team < 2; team++) {
      if (_choices.remove((attempt, team)) == true) _cards[team] = true;
    }
  }

  int settle(int attempt, int team, int basePoints) {
    final key = (attempt, team);
    if (!_active || !_settled.add(key)) return 0;
    _played[team]++;
    if (basePoints <= 0) return 0;
    if (_contracts[team]) _progress[team]++;
    return _choices[key] == true ? 1 : 0;
  }

  void complete(List<int> localScores) {
    if (!_active) return;
    if (localScores.length != 2) {
      throw ArgumentError.value(localScores, 'localScores');
    }
    for (var team = 0; team < 2; team++) {
      final result = localScores[team].compareTo(localScores[1 - team]);
      _standings[team] += switch (result) {
        > 0 => 3,
        0 => 1,
        _ => 0,
      };
    }
    _cards = [
      for (var team = 0; team < 2; team++)
        !last && _contracts[team] && _progress[team] >= 2,
    ];
    _completed = true;
  }

  void advance() {
    if (!_completed || last) return;
    _index++;
    _progress = [0, 0];
    _contracts = [false, false];
    _choices.clear();
    _settled.clear();
    _begun = false;
    _completed = false;
  }
}

class TournamentScope extends InheritedWidget {
  const TournamentScope({
    super.key,
    required this.tournament,
    required super.child,
  });

  final Tournament tournament;

  static Tournament? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TournamentScope>()?.tournament;

  @override
  bool updateShouldNotify(TournamentScope oldWidget) =>
      tournament != oldWidget.tournament;
}

class PowerStart extends StatefulWidget {
  const PowerStart({
    super.key,
    required this.attempt,
    required this.teams,
    required this.onStart,
    this.enabled = true,
  });

  final int attempt;
  final List<int> teams;
  final VoidCallback onStart;
  final bool enabled;

  static const startKey = Key('power-start');
  static const handoffKey = Key('power-handoff');
  static const handoffConfirmKey = Key('power-handoff-confirm');
  static const useKey = Key('power-use');
  static const saveKey = Key('power-save');
  static const revealKey = Key('power-reveal');
  static const revealConfirmKey = Key('power-reveal-confirm');

  @override
  PowerStartState createState() => PowerStartState();
}

class PowerStartState extends State<PowerStart> {
  bool _busy = false;
  int? _startedAttempt;

  Future<void> start() async {
    if (!widget.enabled || _busy || _startedAttempt == widget.attempt) return;
    final match = TournamentScope.maybeOf(context);
    final attempt = widget.attempt;
    final eligible = [
      if (match != null)
        for (final team in widget.teams.toSet())
          if (match._canChoose(attempt, team)) team,
    ];
    if (match == null || eligible.isEmpty) {
      setState(() => _startedAttempt = attempt);
      widget.onStart();
      return;
    }

    setState(() => _busy = true);
    try {
      final choices = <int, bool>{};
      for (final team in eligible) {
        final handedOff = await _continue(
          'Παράδοση συσκευής',
          'Δώστε τη συσκευή στην ομάδα «${match.teams[team]}».',
        );
        if (!mounted || !handedOff) return;
        final use = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Έξτρα πόντος'),
            content: const Text(
              'Αν σκοράρετε σε αυτή την προσπάθεια, η κάρτα δίνει '
              'έναν επιπλέον τοπικό πόντο.',
            ),
            actions: [
              TextButton(
                key: PowerStart.saveKey,
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Κράτηση κάρτας'),
              ),
              FilledButton(
                key: PowerStart.useKey,
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Χρήση κάρτας'),
              ),
            ],
          ),
        );
        if (!mounted || use == null) return;
        choices[team] = use;
      }

      final usingCard = [
        for (final choice in choices.entries)
          if (match.commit(attempt, choice.key, choice.value) && choice.value)
            match.teams[choice.key],
      ];
      if (usingCard.isNotEmpty) {
        final confirmed = await _continue(
          'Δεσμεύτηκαν κάρτες',
          usingCard.join(' • '),
          locked: true,
        );
        if (!mounted || !confirmed) {
          match.cancel(attempt);
          return;
        }
        playCue(context, GameCue.power);
      }
      _startedAttempt = attempt;
      widget.onStart();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _continue(
    String title,
    String message, {
    bool locked = false,
  }) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: !locked,
          builder: (context) => PopScope(
            canPop: !locked,
            child: AlertDialog(
              key: locked ? PowerStart.revealKey : PowerStart.handoffKey,
              title: Text(title),
              content: Text(message),
              actions: [
                FilledButton(
                  key: locked
                      ? PowerStart.revealConfirmKey
                      : PowerStart.handoffConfirmKey,
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Συνέχεια'),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    key: PowerStart.startKey,
    onPressed: !widget.enabled || _busy || _startedAttempt == widget.attempt
        ? null
        : start,
    child: const Text('Έναρξη'),
  );
}
