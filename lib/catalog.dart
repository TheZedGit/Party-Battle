import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/services.dart';

import 'session.dart';
import 'words.dart';

const catalogCategories = {'Everyday Life', 'Food & Drinks', 'Sports'};
const catalogCategoryOptions = {
  ...catalogCategories,
  'Animals & Nature',
  'Professions',
  'Technology',
  'Gaming',
  'Science',
};

enum ContentOrigin { both, greek, international }

enum ContentPeriod {
  mixed('Mixed'),
  timeless('Timeless'),
  before2000('Before 2000'),
  years2000('2000s'),
  years2010('2010s'),
  years2020('2020s');

  const ContentPeriod(this.label);
  final String label;
}

class ContentFilters {
  const ContentFilters({
    this.origin = ContentOrigin.both,
    this.period = ContentPeriod.mixed,
  });

  factory ContentFilters.restore(RowData data) => ContentFilters(
    origin: ContentOrigin.values.byName(data['origin'] as String? ?? 'both'),
    period: ContentPeriod.values.byName(data['period'] as String? ?? 'mixed'),
  );

  final ContentOrigin origin;
  final ContentPeriod period;

  RowData snapshot() => {'origin': origin.name, 'period': period.name};

  bool includes(String rowOrigin, String rowPeriod) =>
      (origin == ContentOrigin.both ||
          rowOrigin == 'Universal' ||
          rowOrigin.toLowerCase() == origin.name) &&
      (period == ContentPeriod.mixed || rowPeriod == period.label);
}

const catalogProfiles = ['Casual', 'Standard', 'Competitive'];

const popularAnswerFilterHint =
    'Χρειάζονται τέσσερις πίνακες. Για αρκετές κάρτες, συμπερίλαβε '
    'Καθημερινότητα και Φαγητό και ποτό, με προέλευση Διεθνές ή Και τα δύο '
    'και περίοδο 2010s ή Mixed.';

const _accentedRushLetters = 'άέήίϊΐόύϋΰώς';
const _plainRushLetters = 'αεηιιιουυυωσ';
final _rushLetterVariants = RegExp('[$_accentedRushLetters]');
final _nonRushLetters = RegExp('[^α-ω]');

String _rushExampleKey(String example) => example
    .toLowerCase()
    .replaceAllMapped(
      _rushLetterVariants,
      (match) => _plainRushLetters[_accentedRushLetters.indexOf(match[0]!)],
    )
    .replaceAll(_nonRushLetters, '');

class Catalog {
  Catalog._(this._games);

  final Map<String, List<RowData>> _games;
  late final String fingerprint = sha256
      .convert(utf8.encode(jsonEncode(_games)))
      .toString();
  final _seen = <String, int>{};
  int _reveal = 0;
  Map<String, int> get history => Map.of(_seen);
  void restoreHistory(Map<String, int> history) {
    _seen
      ..clear()
      ..addAll(history);
    _reveal = history.values.fold(0, (n, i) => i >= n ? i + 1 : n);
  }

  static Future<Catalog> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final manifest = await AssetManifest.loadFromAssetBundle(assets);
    final paths = manifest.listAssets().where(
      (path) =>
          path.startsWith('content/el/') &&
          path.endsWith('.json') &&
          path != 'content/el/wordplay.json',
    );
    final games = <String, List<RowData>>{};
    for (final path in paths.toList()..sort()) {
      final pack = jsonDecode(await assets.loadString(path)) as RowData;
      for (final row in List<RowData>.from(pack['cards'] as List)) {
        final game = (row['game'] ?? pack['game']) as String;
        games.putIfAbsent(game, () => []).add(row);
      }
    }
    return Catalog._(games);
  }

  String _key(RowData row) => (row['repeatKey'] ?? row['id']) as String;

  void mark(RowData row) => _seen[_key(row)] = _reveal++;

  bool _eligible(RowData row, String game, String profile) {
    if (game == 'Popular Answer') return eligibleSurvey(row, profile);
    if (row['profile'] != null && row['profile'] != profile) return false;
    if (game == 'Word Rush') {
      final (requiredExamples, minimumLetters) = switch (profile) {
        'Casual' => (30, 0),
        'Standard' => (20, 5),
        'Competitive' => (12, 7),
        _ => throw ArgumentError.value(profile, 'profile'),
      };
      final examples = (row['examples'] as List)
          .whereType<String>()
          .map(_rushExampleKey)
          .where((key) => key.isNotEmpty && key.length >= minimumLetters)
          .toSet();
      return examples.length >= requiredExamples;
    }
    return true;
  }

  List<RowData> _pool(
    String game,
    String profile,
    Set<String> categories,
    ContentFilters filters,
  ) {
    if (!catalogProfiles.contains(profile)) return [];
    final keys = <String>{};
    return [
      for (final row in _games[game] ?? const <RowData>[])
        if (categories.contains(row['category']) &&
            filters.includes(
              row['origin'] as String? ?? 'Universal',
              row['period'] as String? ?? 'Timeless',
            ) &&
            _eligible(row, game, profile) &&
            keys.add(_key(row)))
          row,
    ];
  }

  int fresh(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
    ContentFilters filters = const ContentFilters(),
  }) => _pool(
    game,
    profile,
    categories,
    filters,
  ).where((row) => !_seen.containsKey(_key(row))).length;

  int count(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
    ContentFilters filters = const ContentFilters(),
  }) => _pool(game, profile, categories, filters).length;

  bool ready(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
    ContentFilters filters = const ContentFilters(),
    bool freshOnly = false,
  }) {
    final cards = _pool(
      game,
      profile,
      categories,
      filters,
    ).where((row) => !freshOnly || !_seen.containsKey(_key(row))).toList();
    bool meets(String field, Map<String, int> minimums) =>
        minimums.entries.every(
          (entry) =>
              cards.where((row) => row[field] == entry.key).length >=
              entry.value,
        );

    return switch (game) {
      'Rapid Quiz' => meets('level', {'Easy': 12, 'Medium': 7, 'Hard': 4}),
      'Rank It' => meets('level', {
        'Easy': 2,
        'Medium': 2,
        'Hard': 2,
        'Expert': 2,
      }),
      'Head Guess' => cards.length >= 36,
      'Ten Seconds' => cards.length >= 8,
      'Charades' => meets('variant', switch (profile) {
        'Casual' => {'Classic': 4, 'Modifier': 2},
        'Competitive' => {'Modifier': 2, 'Plot Twist': 4},
        _ => {'Classic': 2, 'Plot Twist': 2, 'Modifier': 2},
      }),
      'Word Rush' || 'Popular Answer' => cards.length >= 4,
      _ => false,
    };
  }

  List<RowData> draw(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
    ContentFilters filters = const ContentFilters(),
  }) {
    final buckets = <String, List<RowData>>{};
    final repeats = <RowData>[];
    for (final row in _pool(game, profile, categories, filters)) {
      if (_seen.containsKey(_key(row))) {
        repeats.add(row);
      } else {
        buckets.putIfAbsent(row['category'] as String, () => []).add(row);
      }
    }
    repeats.sort((a, b) => _seen[_key(a)]!.compareTo(_seen[_key(b)]!));
    final groups = buckets.values.toList()..shuffle();
    for (final group in groups) {
      group.shuffle();
    }
    final fresh = <RowData>[];
    for (var index = 0; groups.any((group) => index < group.length); index++) {
      for (final group in groups) {
        if (index < group.length) fresh.add(group[index]);
      }
    }
    // Mix the half that was played longest ago, so that a second round of the
    // same cards is not a copy of the first. Later cards keep their order.
    final older = repeats.sublist(0, repeats.length ~/ 2)..shuffle();
    for (final cards in [fresh, older]) {
      if (game == 'Rapid Quiz') _spreadQuestions(cards);
      if (game == 'Popular Answer') _spreadSurveyTopics(cards);
    }
    repeats.setAll(0, older);
    final cards = [...fresh, ...repeats];
    return game == 'Rank It' ? _spreadTopics(cards, fresh.length) : cards;
  }

  // A match takes the first two cards of every level. A topic has cards on two
  // levels, so choose the eight together. Unseen cards still come first.
  List<RowData> _spreadTopics(List<RowData> cards, int fresh) {
    final topics = <String>{};
    final taken = <RowData>{};
    for (final level in ['Easy', 'Medium', 'Hard', 'Expert']) {
      for (var n = 0; n < 2; n++) {
        RowData? choice;
        var unseen = false;
        for (final (i, row) in cards.indexed) {
          if (row['level'] != level || taken.contains(row)) continue;
          if (unseen && i >= fresh) break;
          final repeated = topics.contains(row['topic'] ?? _key(row));
          if (!repeated || choice == null) {
            choice = row;
            unseen = i < fresh;
          }
          if (!repeated) break;
        }
        if (choice == null) continue;
        taken.add(choice);
        topics.add((choice['topic'] ?? _key(choice)) as String);
      }
    }
    return [...taken, ...cards.where((row) => !taken.contains(row))];
  }

  // Take one board of every topic before any topic returns. Topics with more
  // boards go first, so that the next match has different topics too.
  void _spreadSurveyTopics(List<RowData> rows) {
    final topics = <String, List<RowData>>{};
    for (final row in rows) {
      topics.putIfAbsent(row['topic'] ?? _key(row), () => []).add(row);
    }
    final order = topics.values.toList();
    for (var index = 0; index < rows.length;) {
      mergeSort(order, compare: (a, b) => b.length.compareTo(a.length));
      for (final topic in order.where((t) => t.isNotEmpty)) {
        rows[index++] = topic.removeLast();
      }
    }
  }

  // Preserve level slots, ask four knowledge questions per sum and rotate
  // through the available arithmetic patterns.
  void _spreadQuestions(List<RowData> rows) {
    final levels = <String, List<int>>{};
    for (var i = 0; i < rows.length; i++) {
      levels.putIfAbsent(rows[i]['level'] as String, () => []).add(i);
    }
    for (final slots in levels.values) {
      final groups = <String, List<RowData>>{};
      for (final slot in slots) {
        final row = rows[slot];
        groups
            .putIfAbsent(row['pattern'] as String? ?? _key(row), () => [])
            .add(row);
      }
      final knowledge = (groups.remove('knowledge') ?? <RowData>[]).iterator;
      var index = 0;
      while (groups.isNotEmpty) {
        final cycle = groups.keys.toList()..shuffle();
        for (final key in cycle) {
          for (int i = 0; i < 4 && knowledge.moveNext(); i++) {
            rows[slots[index++]] = knowledge.current;
          }
          final options = groups[key]!;
          rows[slots[index++]] = options.removeAt(0);
          if (options.isEmpty) groups.remove(key);
        }
      }
      while (knowledge.moveNext()) {
        rows[slots[index++]] = knowledge.current;
      }
    }
  }
}
