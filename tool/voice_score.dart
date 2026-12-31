import 'dart:convert';
import 'dart:io';

import '../lib/judge_rules.dart';

const _invalidRequest = FormatException('Invalid voice scoring request.');
final _letter = RegExp(r'\p{L}', unicode: true);

Future<void> main() async {
  try {
    final deck = await File(
      Platform.script.resolve('../content/el/wordplay.json').toFilePath(),
    ).readAsString();
    stdout.encoding = utf8;
    stdout.writeln(await scoreVoiceJson(stdin, deck));
    await stdout.flush();
  } on Object {
    // Input exceptions can contain the reference or recognized speech.
    exitCode = 1;
  }
}

Future<String> scoreVoiceJson(Stream<List<int>> input, String deck) async {
  try {
    final request = jsonDecode(await utf8.decoder.bind(input).join());
    final cards = (jsonDecode(deck) as Map<String, dynamic>)['cards'] as List;
    final terms = <String>[
      for (final card in cards.cast<Map<String, dynamic>>()) ...[
        card['target'] as String,
        for (final profile in (card['profiles'] as Map).values)
          ...(profile as List).cast<String>(),
      ],
    ];
    return jsonEncode(scoreVoiceRequest(request, terms));
  } on Object {
    throw _invalidRequest;
  }
}

Object scoreVoiceRequest(Object? request, Iterable<String> deck) {
  if (request is! Map || request.length != 1) throw _invalidRequest;

  final terms = <String, String>{};
  for (final term in deck) {
    final normalized = normalizeSpeech(term);
    terms.putIfAbsent(normalized, () => term);
  }

  return switch (request.entries.single) {
    MapEntry(key: 'refs', value: final List refs) => [
      for (final reference in refs) _referenceTerms(_text(reference), terms),
    ],
    MapEntry(key: 'trials', value: final List trials) => [
      for (final trial in trials) _scoreTrial(_fields(trial), terms),
    ],
    MapEntry(key: 'absent', value: final List candidates) => [
      for (final candidate in candidates) _isAbsent(_fields(candidate)),
    ],
    _ => throw _invalidRequest,
  };
}

String _text(Object? value) {
  if (value is String) return value;
  throw _invalidRequest;
}

Map _fields(Object? value) {
  if (value is Map) return value;
  throw _invalidRequest;
}

List<String> _referenceTerms(String reference, Map<String, String> terms) {
  final eligible = terms.keys.where(
    (term) => _letter.allMatches(term).length >= 4,
  );
  return [
    for (final term in matchingSpeechExamples(reference, eligible))
      terms[term]!,
  ];
}

bool _isAbsent(Map fields) {
  final negative = normalizeSpeech(_text(fields['negative']));
  if (negative.isEmpty) throw _invalidRequest;
  return matchingWordplayTerms(_text(fields['reference']), [negative]).isEmpty;
}

Map<String, bool> _scoreTrial(Map fields, Map<String, String> terms) {
  final positive = normalizeSpeech(_text(fields['positive']));
  final negative = normalizeSpeech(_text(fields['negative']));
  final reference = _text(fields['reference']);
  if (!terms.containsKey(positive) ||
      !terms.containsKey(negative) ||
      matchingSpeechExamples(reference, [positive]).isEmpty ||
      !_isAbsent(fields)) {
    throw _invalidRequest;
  }
  final heard = _text(fields['heard'] ?? '');
  final matches = matchingWordplayTerms(heard, [positive, negative]);
  final exactMatches = matchingSpeechExamples(heard, [positive, negative]);
  return {
    'hit': matches.contains(positive),
    'alarm': matches.contains(negative),
    'silent': normalizeSpeech(heard).isEmpty,
    'exact': exactMatches.contains(positive),
    'exactNegative': exactMatches.contains(negative),
    'referenceHit': matchingWordplayTerms(reference, [positive]).isNotEmpty,
  };
}
