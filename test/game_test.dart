import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/game.dart';

void main() {
  final text = File('content/el/wordplay.json').readAsStringSync();
  late Deck deck;
  late Set<String> selected;
  late MatchGame game;

  setUp(() {
    deck = Deck.fromJson(text);
    selected = deck.categories.take(3).toSet();
    game = MatchGame(deck, selected, 'Standard');
  });

  test('actual asset, category boundaries and preflight do not reveal', () {
    expect(deck.categories.length, 8);
    expect(deck.available(deck.categories.toSet()), 192);
    expect(deck.available(selected), 72);
    expect(deck.fresh(selected), 72);
    expect(game.current, isNull);
    for (final n in [2, 6]) {
      expect(
        () => MatchGame(deck, deck.categories.take(n).toSet(), 'Casual'),
        throwsArgumentError,
      );
    }
    expect(() => MatchGame(deck, selected, 'Expert'), throwsArgumentError);
    expect(() => game.start(4), throwsArgumentError);
  });

  test('duplicated records cannot inflate preflight counts', () {
    final json = jsonDecode(text) as Map<String, dynamic>;
    final cards = json['cards'] as List;
    cards.add(cards.first);
    expect(Deck.fromJson(jsonEncode(json)).available(selected), 72);
  });

  test('profile bans are exact prefixes and points follow chosen level', () {
    final cards = jsonDecode(text)['cards'] as List;
    for (final profile in ['Casual', 'Standard', 'Competitive']) {
      for (var level = 1; level <= 3; level++) {
        final match = MatchGame(deck, selected, profile)..start(level);
        final card = match.current!;
        final source = cards.singleWhere((c) => c['id'] == card.id);
        expect(card.forbidden, source['profiles'][profile].take(level * 2 + 1));
        match.mark(Outcome.correct);
        match.mark(Outcome.violation);
        expect(match.points, level);
      }
    }
  });

  test('fresh cards balanced, history survives changes, oldest recycled', () {
    final seen = <String>[];
    final counts = <String, int>{};
    game.start(1);
    for (var i = 0; i < 72; i++) {
      if (i == 10) {
        expect(deck.fresh(selected), 62);
        game = MatchGame(deck, selected, 'Competitive')..start(3);
      }
      final card = game.current!;
      seen.add(card.id);
      if (i < 9) {
        counts.update(card.category, (n) => n + 1, ifAbsent: () => 1);
      }
      if (i != 9) game.mark(Outcome.violation);
    }
    expect(counts.values, unorderedEquals([3, 3, 3]));
    expect(seen.toSet().length, 72);
    expect(deck.fresh(selected), 0);
    // Only a card of the older half may return, in an order nobody knows.
    expect(seen.take(36), contains(game.current!.id));
  });

  test('a target returns only after the rest of the pool in one match', () {
    for (var run = 0; run < 20; run++) {
      deck.restoreHistory({});
      MatchGame draw(int cards) {
        final match = MatchGame(deck, selected, 'Standard')..start(1);
        for (var i = 1; i < cards; i++) {
          match.mark(Outcome.correct);
        }
        return match;
      }

      draw(72);
      expect(deck.fresh(selected), 0);
      final match = draw(72);
      expect({
        for (final e in match.entries) e.card.id,
        match.current!.id,
      }, hasLength(72));
    }
  });

  test('13 cards from 3 categories split 5/4/4', () {
    game.start(2);
    final counts = <String, int>{};
    for (var i = 0; i < 13; i++) {
      counts.update(game.current!.category, (n) => n + 1, ifAbsent: () => 1);
      game.mark(Outcome.correct);
    }
    expect(counts.values, unorderedEquals([5, 4, 4]));
  });

  test('absolute ticks preserve penalties, timeout only recorded once', () {
    game.start(3);
    game.tick(5);
    game.mark(Outcome.pass);
    game.mark(Outcome.pass);
    expect(game.remaining, 55);
    game.mark(Outcome.pass);
    game.tick(5);
    game.tick(1);
    expect(game.remaining, 52);
    game.mark(Outcome.pass);
    game.tick(53);
    expect(game.remaining, 1);
    game.tick(54);
    game.tick(60);
    game.mark(Outcome.correct);
    expect(game.playing, isFalse);
    expect(game.remaining, 0);
    expect(game.entries.length, 5);
    expect(game.entries.last.outcome, Outcome.timeout);
    expect(game.points, 0);
    expect(game.current, isNull);
  });

  test('third pass with two seconds left ends without an extra draw', () {
    game.start(2);
    game.mark(Outcome.pass);
    game.mark(Outcome.pass);
    game.tick(58);
    game.mark(Outcome.pass);
    expect(deck.fresh(selected), 69);
    expect(game.playing, isFalse);
    expect(game.remaining, 0);
    expect(game.entries.length, 3);
    game.correct(2, Outcome.correct);
    expect(game.points, 2);
    expect(game.remaining, 0);
    expect(game.passes, 3);
  });

  test('ABBA, provisional corrections, per-turn reset and idempotent lock', () {
    final first = game.team;
    for (var i = 0; i < 4; i++) {
      expect(game.turn, i);
      expect(game.team, [first, 1 - first, 1 - first, first][i]);
      expect(game.current, isNull);
      game.start(2);
      expect(game.remaining, 60);
      expect(game.passes, 0);
      expect(game.entries, isEmpty);
      game.mark(Outcome.pass);
      game.mark(Outcome.correct);
      game.tick(60);
      final before = game.scores[game.team];
      final owner = game.team;
      game.correct(0, Outcome.correct);
      expect(game.points, 4);
      expect(game.scores[owner], before);
      game.confirm();
      game.confirm();
      expect(game.scores[owner], before + 4);
    }
    expect(game.finished, isTrue);
    expect(game.scores, [8, 8]);
    expect(game.turn, 3);
    expect(game.current, isNull);
  });
}
