import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

import 'catalog.dart';
import 'round_rules.dart';

const _profiles = ['Casual', 'Standard', 'Competitive'];

class WordCard {
  final String id;
  final String target;
  final String category;
  final String? sense;
  final List<String> forbidden;

  WordCard._(_Target source, String profile, int level)
    : id = source.id,
      target = source.target,
      category = source.category,
      sense = source.sense,
      forbidden = List.unmodifiable(
        source.profiles[profile]!.take(2 * level + 1),
      );
}

class _Target {
  final String id;
  final String target;
  final String category;
  final String? sense;
  final Map<String, List<String>> profiles;
  final String origin;
  final String period;

  _Target(Map<String, dynamic> row)
    : id = (row['id'] as String).trim(),
      target = (row['target'] as String).trim(),
      category = (row['category'] as String).trim(),
      sense = row['sense'] as String?,
      origin = row['origin'] as String? ?? 'Universal',
      period = row['period'] as String? ?? 'Timeless',
      profiles = {
        for (final profile in _profiles)
          profile: List<String>.from(row['profiles'][profile] as List),
      } {
    if (id.isEmpty || target.isEmpty || category.isEmpty) {
      throw const FormatException('Empty Wordplay field');
    }
    for (final words in profiles.values) {
      final keys = words.map((w) => w.trim().toLowerCase()).toSet();
      if (words.length != 7 ||
          keys.length != 7 ||
          keys.contains('') ||
          keys.contains(target.toLowerCase())) {
        throw FormatException('Invalid forbidden words for $id');
      }
    }
  }
}

/// One deck per app session. Only a reveal changes the history.
class Deck {
  final _targets = <_Target>[];
  final _seen = <String, int>{};
  final _random = Random();
  int _serial = 0;
  Map<String, int> get history => Map.of(_seen);
  void restoreHistory(Map<String, int> history) {
    _seen
      ..clear()
      ..addAll(history);
    _serial = history.values.fold(0, max);
  }

  final String fingerprint;
  Deck.fromJson(String text)
    : fingerprint = sha256.convert(utf8.encode(text)).toString() {
    final data = jsonDecode(text) as Map<String, dynamic>;
    final ids = <String>{};
    final targets = <String>{};
    for (final row in data['cards'] as List) {
      final card = _Target(row as Map<String, dynamic>);
      if (ids.add(card.id) && targets.add(card.target.toLowerCase())) {
        _targets.add(card);
      }
    }
    if (_targets.isEmpty) throw const FormatException('Empty Wordplay pack');
  }

  List<String> get categories =>
      _targets.map((c) => c.category).toSet().toList();

  Iterable<_Target> _eligible(Set<String> selected, ContentFilters filters) =>
      _targets.where(
        (c) =>
            selected.contains(c.category) &&
            filters.includes(c.origin, c.period),
      );

  int available(
    Set<String> selected, {
    ContentFilters filters = const ContentFilters(),
  }) => _eligible(selected, filters).length;

  int fresh(
    Set<String> selected, {
    ContentFilters filters = const ContentFilters(),
  }) => _eligible(
    selected,
    filters,
  ).where((c) => !_seen.containsKey(c.id)).length;

  WordCard _draw(
    Set<String> selected,
    Map<String, int> counts,
    String profile,
    int level,
    ContentFilters filters,
    int start,
  ) {
    final cards = _eligible(selected, filters).toList();
    var options = cards.where((c) => !_seen.containsKey(c.id)).toList();
    if (options.isEmpty) {
      // Any card of the half that was played longest ago may return.
      // Cards of this match, revealed after its start, wait for the others.
      final rest = cards.where((c) => _seen[c.id]! <= start).toList();
      options = rest.isEmpty ? cards : rest;
      options.sort((a, b) => _seen[a.id]!.compareTo(_seen[b.id]!));
      options = options.sublist(0, (options.length + 1) ~/ 2);
    }
    // Prefer the category shown least, at random among equals.
    options.shuffle(_random);
    final pick = options.reduce(
      (a, b) => (counts[a.category] ?? 0) <= (counts[b.category] ?? 0) ? a : b,
    );
    counts.update(pick.category, (n) => n + 1, ifAbsent: () => 1);
    _seen[pick.id] = ++_serial;
    return WordCard._(pick, profile, level);
  }
}

enum Outcome { correct, pass, violation, timeout }

class Entry {
  final WordCard card;
  final Outcome outcome;

  const Entry(this.card, this.outcome);
}

enum _Phase { handoff, playing, review, finished }

class MatchGame {
  final Deck _deck;
  final Set<String> _selected;
  final String profile;
  final int _first;
  final ContentFilters filters;
  final _counts = <String, int>{};

  /// The last reveal before this match.
  final int _start;
  final _scores = [0, 0];
  final _entries = <Entry>[];

  MatchGame(
    this._deck,
    Set<String> categories,
    this.profile, {
    int? first,
    this.filters = const ContentFilters(),
  }) : _selected = Set.unmodifiable(categories),
       _start = _deck._serial,
       _first = first ?? _deck._random.nextInt(2) {
    if (!_profiles.contains(profile)) throw ArgumentError.value(profile);
    if (_selected.length < 3 ||
        _selected.length > 5 ||
        !_deck.categories.toSet().containsAll(_selected) ||
        _deck.available(_selected, filters: filters) < 36) {
      throw ArgumentError.value(categories, 'categories');
    }
  }

  _Phase _phase = _Phase.handoff;
  WordCard? _current;
  int _turn = 0;
  int _level = 1;
  int _passes = 0;
  int _elapsed = 0;

  int get turn => _turn;
  int get first => _first;

  // Only confirmed turns contribute. Reveals live separately in Deck.history.
  Map<String, dynamic> checkpoint() => {
    'categories': _selected.toList(),
    'profile': profile,
    ...filters.snapshot(),
    'first': _first,
    'turn': _turn,
    'scores': scores,
    'counts': Map.of(_counts),
  };

  factory MatchGame.restore(Deck deck, Map<String, dynamic> data) {
    final game = MatchGame(
      deck,
      Set<String>.from(data['categories']),
      data['profile'],
      first: data['first'],
      filters: ContentFilters.restore(data),
    );
    game._turn = data['turn'];
    game._scores.setAll(0, List<int>.from(data['scores']));
    game._counts.addAll(Map<String, int>.from(data['counts']));
    if (game._turn < 0 ||
        game._turn >= attemptCount('Wordplay') ||
        ![0, 1].contains(game._first))
      throw const FormatException('Wordplay turn');
    return game;
  }
  int get team => attemptLead('Wordplay', _first, _turn);
  List<int> get scores => List.unmodifiable(_scores);
  int get passes => _passes;
  int get remaining => max(0, 60 - _elapsed - 3 * max(0, _passes - 2));
  int get points =>
      _level * _entries.where((e) => e.outcome == Outcome.correct).length;
  bool get finished => _phase == _Phase.finished;
  bool get playing => _phase == _Phase.playing;
  List<Entry> get entries => List.unmodifiable(_entries);
  WordCard? get current => _current;

  void start(int level) {
    if (_phase != _Phase.handoff) return;
    if (level < 1 || level > 3) throw ArgumentError.value(level);
    _level = level;
    _phase = _Phase.playing;
    _advanceCard();
  }

  /// Whole seconds since reveal, ignoring duplicate or late callbacks.
  void tick(int elapsedSeconds) {
    if (!playing || elapsedSeconds <= _elapsed) return;
    _elapsed = elapsedSeconds;
    if (remaining == 0) {
      _entries.add(Entry(_current!, Outcome.timeout));
      _advanceCard();
    }
  }

  void mark(Outcome outcome) {
    if (!playing || outcome == Outcome.timeout) return;
    _entries.add(Entry(_current!, outcome));
    if (outcome == Outcome.pass) _passes++;
    _advanceCard();
  }

  void _advanceCard() {
    if (remaining == 0) {
      _current = null;
      _phase = _Phase.review;
    } else {
      _current = _deck._draw(
        _selected,
        _counts,
        profile,
        _level,
        filters,
        _start,
      );
    }
  }

  /// Review changes the scored decision, never the elapsed penalty timeline.
  void correct(int index, Outcome outcome) {
    if (_phase != _Phase.review) return;
    _entries[index] = Entry(_entries[index].card, outcome);
  }

  void confirm({int bonus = 0}) {
    if (_phase != _Phase.review) return;
    _scores[team] += points + bonus;
    if (_turn + 1 == attemptCount('Wordplay')) {
      _phase = _Phase.finished;
      return;
    }
    _turn++;
    _entries.clear();
    _passes = 0;
    _elapsed = 0;
    _phase = _Phase.handoff;
  }
}
