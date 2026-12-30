import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/judge_rules.dart';
import 'package:party_battle/wordplay_forms.dart';

const positive = {'exact', 'inflection', 'derivative', 'compound'};
const negative = {'near', 'unrelated'};

void main() {
  final cards =
      (jsonDecode(File('content/el/wordplay.json').readAsStringSync())['cards']
          as List);
  final vocabulary = <String>{
    for (final c in cards) ...[
      c['target'] as String,
      for (final terms in (c['profiles'] as Map).values)
        ...List<String>.from(terms),
    ],
  };

  test(
    'Every active Greek target and clue still respects whole-word boundaries',
    () {
      final canon = vocabulary.map(normalizeSpeech).toSet();
      expect(canon, isNot(contains('')));
      for (final word in vocabulary) {
        final label = normalizeSpeech(word);
        expect(matchingWordplayTerms('«${word.toUpperCase()}!»', [word]), {
          label,
        }, reason: word);
        expect(
          matchingWordplayTerms('χ${word}χ', [word]),
          isEmpty,
          reason: word,
        );
      }
      final keys = <String>{};
      for (final e in wordplayForms.entries) {
        final key = normalizeSpeech(e.key);
        expect(canon, contains(key), reason: e.key);
        expect(keys.add(key), isTrue, reason: 'Duplicate key ${e.key}');
        for (final form in e.value) {
          expect(normalizeSpeech(form), isNotEmpty);
          expect(matchingWordplayTerms(form, [e.key]), {
            key,
          }, reason: '${e.key} / $form');
        }
      }
      for (final card in cards) {
        expect(
          keys,
          contains(normalizeSpeech(card['target'])),
          reason: card['id'],
        );
      }
      // ignore: avoid_print
      print(
        'Greek vocabulary: ${canon.length} distinct normalized terms, ${keys.intersection(canon).length} listed.',
      );
    },
  );

  final canon = vocabulary.map(normalizeSpeech).toSet();
  for (final check in [false, true]) {
    final file = check ? 'greek_check' : 'greek_speech';
    final kinds = {...positive, ...negative}
      ..removeWhere((k) => check && k == 'exact');
    test('Greek transcript accuracy on $file', () {
      final lines = File('test/fixtures/$file.tsv').readAsLinesSync();
      expect(lines.first, 'kind\tword\tutterance');
      final pairs = <String>{};
      if (check) {
        for (final row in File(
          'test/fixtures/greek_speech.tsv',
        ).readAsLinesSync().skip(1)) {
          final [_, word, utterance] = row.split('\t');
          pairs.add('${normalizeSpeech(word)}|${normalizeSpeech(utterance)}');
        }
      }
      final counts = <String, int>{},
          old = <String, int>{},
          hits = <String, int>{};
      final missed = <String>[], alarms = <String>[];
      for (final line in lines.skip(1)) {
        final [kind, word, utterance] = line.split('\t');
        final label = normalizeSpeech(word);
        final spoken = normalizeSpeech(utterance);
        expect(canon, contains(label), reason: line);
        expect(spoken, isNotEmpty);
        expect(pairs.add('$label|$spoken'), isTrue, reason: line);
        final exact = matchingSpeechExamples(utterance, [word]).contains(label);
        final found = matchingWordplayTerms(utterance, [word]).contains(label);
        counts[kind] = (counts[kind] ?? 0) + 1;
        old[kind] = (old[kind] ?? 0) + (exact ? 1 : 0);
        hits[kind] = (hits[kind] ?? 0) + (found ? 1 : 0);
        if (!found && positive.contains(kind)) missed.add(line);
        if (found && negative.contains(kind)) alarms.add(line);
      }
      expect(counts.keys, unorderedEquals(kinds));
      int sum(Set<String> kinds, Map<String, int> values) =>
          kinds.fold(0, (n, k) => n + (values[k] ?? 0));
      for (final kind in kinds) {
        expect(counts[kind], check ? (negative.contains(kind) ? 15 : 10) : 40);
        // ignore: avoid_print
        print('$kind: matches ${old[kind]} -> ${hits[kind]} / ${counts[kind]}');
      }
      final positives = sum(positive, counts),
          negatives = sum(negative, counts);
      final tp = sum(positive, hits), fp = sum(negative, hits);
      // ignore: avoid_print
      print('TP=$tp FN=${positives - tp} TN=${negatives - fp} FP=$fp');
      if (const bool.fromEnvironment('SHOW_MISSES')) {
        for (final line in [...missed, ...alarms]) {
          // ignore: avoid_print
          print(line);
        }
      }
      if (!check) {
        expect(old['exact'], counts['exact']);
        expect(hits['exact'], counts['exact']);
      }
      for (final kind in ['inflection', 'derivative', 'compound']) {
        expect(old[kind], 0, reason: 'Each form must differ from its label');
        expect(hits[kind], counts[kind], reason: missed.join('\n'));
      }
      expect(alarms, isEmpty);
    });
  }
}
