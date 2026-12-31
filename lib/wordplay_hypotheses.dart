import 'judge_rules.dart';

final _greekTerm = RegExp(r'^(?:(?=\p{Script=Greek})\p{L}| )+$', unicode: true);

({String term, bool fromAlternatives})? matchWordplayHypotheses(
  String text,
  List<String> words, {
  Object? alternatives,
}) {
  final exact = matchingSpeechExamples(text, words);
  final primaryMatches = exact.isNotEmpty
      ? exact
      : matchingWordplayTerms(text, words);
  for (final word in words) {
    if (primaryMatches.contains(normalizeSpeech(word))) {
      return (term: word, fromAlternatives: false);
    }
  }

  // Native attaches alternatives only to the final result.
  if (alternatives is! List || alternatives.length != 2) return null;
  final first = alternatives[0];
  final second = alternatives[1];
  if (first is! String || second is! String) return null;
  final primary = normalizeSpeech(text);
  final a = normalizeSpeech(first);
  final b = normalizeSpeech(second);
  if (primary.isEmpty ||
      a.isEmpty ||
      b.isEmpty ||
      a == b ||
      a == primary ||
      b == primary) {
    return null;
  }

  final firstMatches = matchingSpeechExamples(first, words);
  final secondMatches = matchingSpeechExamples(second, words);
  for (final word in words) {
    final term = normalizeSpeech(word);
    if (firstMatches.contains(term) &&
        secondMatches.contains(term) &&
        _greekTerm.hasMatch(term) &&
        term.replaceAll(' ', '').runes.length >= 5) {
      return (term: word, fromAlternatives: true);
    }
  }
  return null;
}
