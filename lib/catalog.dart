import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:flutter/services.dart';

import 'session.dart';
import 'words.dart';

const catalogCategories = {'Everyday Life', 'Food & Drinks', 'Sports'};
const catalogProfiles = ['Casual', 'Standard', 'Competitive'];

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

  List<RowData> _pool(String game, String profile, Set<String> categories) {
    if (!catalogProfiles.contains(profile)) return [];
    final keys = <String>{};
    return [
      for (final row in _games[game] ?? const <RowData>[])
        if (categories.contains(row['category']) &&
            _eligible(row, game, profile) &&
            keys.add(_key(row)))
          row,
    ];
  }

  int fresh(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
  }) => _pool(
    game,
    profile,
    categories,
  ).where((row) => !_seen.containsKey(_key(row))).length;

  int count(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
  }) => _pool(game, profile, categories).length;

  bool ready(
    String game,
    String profile, {
    Set<String> categories = catalogCategories,
    bool freshOnly = false,
  }) {
    final cards = _pool(
      game,
      profile,
      categories,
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
  }) {
    final buckets = <String, List<RowData>>{};
    final repeats = <RowData>[];
    for (final row in _pool(game, profile, categories)) {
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
    return [...fresh, ...repeats];
  }
}
