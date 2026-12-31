import 'judge_rules.dart';

String? matchWordplayText(String text, List<String> words) {
  final exact = matchingSpeechExamples(text, words);
  final matches = exact.isNotEmpty ? exact : matchingWordplayTerms(text, words);
  for (final word in words) {
    if (matches.contains(normalizeSpeech(word))) return word;
  }
  return null;
}
