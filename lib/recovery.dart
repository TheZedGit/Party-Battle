import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'catalog.dart';
import 'game.dart';
import 'session.dart';
import 'save_store.dart';
import 'tournament.dart';

/// Host-only journal. LAN credentials, drafts, speech and live clocks never enter it.
class Recovery {
  Recovery(
    this.store,
    this.deck,
    this.catalog, {
    RowData? initial,
    bool unavailable = false,
  }) : _stored = {
         _words: _latest(deck.history),
         _cards: _latest(catalog.history),
       } {
    failed.value = unavailable;
    if (initial != null) {
      if (initial['version'] == 1 && initial['pack'] == pack) {
        pending = initial;
      } else {
        incompatible = true;
        clear();
      }
    }
  }

  final SaveStore? store;
  final Deck deck;
  final Catalog catalog;
  final failed = ValueNotifier(false);
  final saving = ValueNotifier(false);
  int _locks = 0;
  bool incompatible = false;
  RowData? pending;
  String get pack => 'el:2:${deck.fingerprint}:${catalog.fingerprint}';

  static Future<Recovery> load(Deck deck, Catalog catalog) async {
    try {
      return await open(await SaveStore.open(), deck, catalog);
    } catch (_) {
      return Recovery(null, deck, catalog, unavailable: true);
    }
  }

  /// Brings back the cards played recently, also in matches that are over.
  static Future<Recovery> open(
    SaveStore? store,
    Deck deck,
    Catalog catalog,
  ) async {
    final initial = await store?.read();
    var history = const <String, Map<String, int>>{};
    var failed = false;
    try {
      history = await store?.readHistory() ?? history;
    } catch (_) {
      // The saved match is worth more than the history.
      failed = true;
    }
    deck.restoreHistory(history[_words] ?? const {});
    catalog.restoreHistory(history[_cards] ?? const {});
    return Recovery(
      store,
      deck,
      catalog,
      initial: initial,
      unavailable: failed,
    );
  }

  static const _words = 'wordplay', _cards = 'catalog';
  static int _latest(Map<String, int> seen) => seen.values.fold(-1, max);

  /// The last reveal of each deck that was handed to the store.
  final Map<String, int> _stored;

  /// Matches saved up to version 0.5 carry the history inside them.
  void restoreHistory() {
    final data = pending!;
    if (data['wordHistory'] case final Map seen when deck.history.isEmpty) {
      deck.restoreHistory(Map<String, int>.from(seen));
    }
    if (data['catalogHistory'] case final Map seen
        when catalog.history.isEmpty) {
      catalog.restoreHistory(Map<String, int>.from(seen));
    }
    recordReveals();
  }

  void recordReveals() {
    for (final (name, seen) in [
      (_words, deck.history),
      (_cards, catalog.history),
    ]) {
      final stored = _stored[name]!;
      final cards = {
        for (final MapEntry(:key, :value) in seen.entries)
          if (value > stored) key: value,
      };
      if (cards.isEmpty) continue;
      _stored[name] = _latest(cards);
      _track(store?.addHistory(name, cards), lock: false);
    }
  }

  static Tournament restoreTournament(RowData data) {
    final state = data['tournament'] as RowData;
    final index = data['attempt']?['index'] as int? ?? 0;
    // Rapid Fire locks each question but settles its Power Card after three.
    final partial =
        state['games'][state['index']] == 'Rapid Quiz' &&
        index < 12 &&
        index % 3 != 0;
    return Tournament.restore(state, keepAttempt: partial ? index ~/ 3 : null);
  }

  void validate() {
    final data = pending!;
    void require(bool condition) {
      if (!condition) throw const FormatException('Invalid match');
    }

    bool pair(dynamic value) =>
        value is List &&
        value.length == 2 &&
        value.every((n) => n is int && n >= 0);
    bool roster(dynamic value) =>
        value is List &&
        value.length == 2 &&
        value.every(
          (r) =>
              r is List &&
              r.length >= 2 &&
              r.length <= 6 &&
              r.every((n) => n is String),
        );
    bool flags(dynamic value) =>
        value is List && value.length == 2 && value.every((x) => x is bool);
    String game, profile;
    final savedCategories = data['categories'] as List?;
    final categories =
        savedCategories?.cast<String>().toSet() ?? catalogCategories;
    final filters = ContentFilters.restore(data);
    require(categories.length >= 3 && categories.length <= 5);

    bool ready(String game, String profile) => game == 'Wordplay'
        ? deck.available(categories, filters: filters) >= 36
        : catalog.ready(
            game,
            profile,
            categories: categories,
            filters: filters,
          );
    if (data['mode'] == 'tournament') {
      final t = restoreTournament(data);
      require(t.index >= 0 && t.index < t.games.length && !t.finished);
      final page = data['page'];
      require(['briefing', 'table', 'recap'].contains(page));
      require(
        flags(data['optIns']) &&
            flags(t.cards) &&
            flags(t.contracts) &&
            pair(t.progress),
      );
      final results = data['results'] as List;
      require(results.length == t.index + (page == 'recap' ? 1 : 0));
      for (final r in results) {
        require(r['game'] is String && pair(r['scores']) && pair(r['points']));
      }
      require(t.games.every((name) => ready(name, t.profile)));
      if (page != 'table') return;
      require(roster(data['roster']));
      game = t.game;
      profile = t.profile;
    } else {
      require(
        data['mode'] == 'single' &&
            roster(data['players']) &&
            [0, 1].contains(data['first']),
      );
      require(List<String>.from(data['teams']).length == 2);
      game = data['game'];
      profile = data['profile'];
      require(savedCategories != null && ready(game, profile));
    }
    final attempt = data['attempt'] as RowData?;
    if (attempt == null) return;
    require(pair(attempt['scores']));
    if (game == 'Wordplay') {
      final saved = MatchGame.restore(deck, attempt);
      require(
        saved.profile == profile &&
            saved.filters.origin == filters.origin &&
            saved.filters.period == filters.period &&
            setEquals(Set<String>.from(attempt['categories']), categories),
      );
      return;
    }
    final (field, limit) = switch (game) {
      'Rapid Quiz' => ('index', 15),
      'Rank It' => ('index', 8),
      'Head Guess' => ('turn', 4),
      'Ten Seconds' => ('turn', 8),
      'Charades' => ('turn', 6),
      'Word Rush' || 'Popular Answer' => ('round', 4),
      _ => throw const FormatException('Unknown game'),
    };
    final position = attempt[field] as int;
    require(position >= 0 && position < limit);
    if (game == 'Popular Answer') {
      final ids = attempt['lockedSurveyIds'];
      final eligibleIds = catalog
          .draw(game, profile, categories: categories, filters: filters)
          .map((card) => card['id'])
          .toSet();
      require(
        ids is List &&
            ids.length == position &&
            ids.toSet().length == position &&
            ids.every((id) => id is String && eligibleIds.contains(id)),
      );
    }
    if (field == 'index') {
      require(
        [0, 1, 2].contains(attempt['streak']) && attempt['rapidPoints'] is int,
      );
    }
    if (attempt['reboundCardId'] != null) {
      require(
        game == 'Ten Seconds' &&
            catalog
                .draw(game, profile, categories: categories, filters: filters)
                .any((c) => c['id'] == attempt['reboundCardId']),
      );
    }
  }

  void _track(Future<void>? operation, {required bool lock}) {
    if (operation == null) return;
    if (lock && ++_locks == 1) saving.value = true;
    unawaited(
      operation
          .catchError((Object error) {
            failed.value = true;
          })
          .whenComplete(() {
            if (lock && --_locks == 0) saving.value = false;
          }),
    );
  }

  // A new handoff, locked score, recap or completion must not be announced
  // while its transaction is still queued. Draft actions still journal in FIFO.
  String _boundary(RowData? data) {
    final a = data?['attempt'];
    return jsonEncode([
      data?['mode'],
      data?['page'],
      data?['tournament']?['index'],
      a?['turn'],
      a?['round'],
      a?['index'],
      a?['scores'],
      a?['reboundCardId'],
    ]);
  }

  void save(RowData state) {
    // Snapshot synchronously, before callbacks mutate the next attempt.
    final data =
        jsonDecode(jsonEncode({...state, 'version': 1, 'pack': pack}))
            as RowData;
    final lock = _boundary(pending) != _boundary(data);
    pending = data;
    _track(store?.write(data), lock: lock);
    recordReveals();
  }

  void clear() {
    recordReveals();
    pending = null;
    _track(store?.clear(), lock: true);
  }
}
