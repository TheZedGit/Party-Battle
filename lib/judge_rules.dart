import 'wordplay_forms.dart';

const _greekAccents = <String, String>{
  'ά': 'α',
  'έ': 'ε',
  'ή': 'η',
  'ί': 'ι',
  'ϊ': 'ι',
  'ΐ': 'ι',
  'ό': 'ο',
  'ύ': 'υ',
  'ϋ': 'υ',
  'ΰ': 'υ',
  'ώ': 'ω',
  'ς': 'σ',
};
final _marks = RegExp(r'\p{M}+', unicode: true);
final _delimiters = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _integer = RegExp(r'^-?[0-9]+$');
final _negativeNumber = RegExp(r'^[-−]\s*(?=[0-9])');

String normalizeSpeech(String input) => input
    .toLowerCase()
    .replaceAll(_marks, '')
    .split('')
    .map((letter) => _greekAccents[letter] ?? letter)
    .join()
    .replaceAll(_delimiters, ' ')
    .trim();

Set<String> matchingSpeechExamples(String text, Iterable<String> examples) {
  final spoken = ' ${normalizeSpeech(text)} ';
  return {
    for (final example in examples.map(normalizeSpeech))
      if (example.isNotEmpty && spoken.contains(' $example ')) example,
  };
}

final _normalizedWordplayForms = _buildNormalizedWordplayForms();

Map<String, Set<String>> _buildNormalizedWordplayForms() {
  final formsByTerm = <String, Set<String>>{};
  for (final entry in wordplayForms.entries) {
    final term = normalizeSpeech(entry.key);
    if (term.isEmpty) continue;
    formsByTerm
        .putIfAbsent(term, () => <String>{})
        .addAll(
          entry.value.map(normalizeSpeech).where((form) => form.isNotEmpty),
        );
  }
  return Map.unmodifiable(
    formsByTerm.map((term, forms) => MapEntry(term, Set.unmodifiable(forms))),
  );
}

Set<String> matchingWordplayTerms(String text, Iterable<String> words) {
  final spoken = ' ${normalizeSpeech(text)} ';
  return {
    for (final term in words.map(normalizeSpeech))
      if (term.isNotEmpty &&
          (spoken.contains(' $term ') ||
              (_normalizedWordplayForms[term]?.any(
                    (form) => spoken.contains(' $form '),
                  ) ??
                  false)))
        term,
  };
}

Set<String> countableSpeechExamples(String text, Iterable<String> examples) {
  final candidates =
      examples
          .map(normalizeSpeech)
          .where((example) => example.isNotEmpty)
          .toSet()
          .toList()
        ..sort((first, second) => second.length.compareTo(first.length));
  if (candidates.isEmpty) return {};
  final choices = candidates.map(RegExp.escape).join('|');
  // Match a whole example and leave the closing space available to the
  // next match. Longer alternatives at the same position take precedence.
  final pattern = RegExp('(?:^| )($choices)(?= |\$)');
  return {
    for (final match in pattern.allMatches(normalizeSpeech(text))) match[1]!,
  };
}

String latestRushCandidate(String normalized, Iterable<String> examples) {
  final padded = ' $normalized';
  var longest = '';
  for (final example in examples.map(normalizeSpeech)) {
    if (example.length > longest.length && padded.endsWith(' $example')) {
      longest = example;
    }
  }
  return longest.isEmpty ? normalized.split(' ').last : longest;
}

bool matchesQuizAnswer(String text, Iterable<String> answers) {
  final spoken = normalizeSpeech(
    text.trim().replaceFirst(_negativeNumber, 'μείον '),
  );
  if (spoken.isEmpty) return false;
  for (final answer in answers) {
    final trimmed = answer.trim();
    if (_integer.hasMatch(trimmed)) {
      final expected = normalizeSpeech(
        trimmed.replaceFirst(_negativeNumber, 'μείον '),
      );
      if (spoken == expected) return true;
      final number = int.tryParse(trimmed);
      if (number != null && number >= -9999 && number <= 9999) {
        final prefix = number < 0 ? 'μειον ' : '';
        if (_spokenIntegers(
          number.abs(),
        ).any((item) => spoken == '$prefix$item')) {
          return true;
        }
      }
    } else if (spoken == normalizeSpeech(answer)) {
      return true;
    }
  }
  return false;
}

const _units = [
  ['μηδεν'],
  ['ενα', 'μια', 'ενασ', 'μιαν'],
  ['δυο'],
  ['τρια', 'τρεισ'],
  ['τεσσερα', 'τεσσερισ'],
  ['πεντε'],
  ['εξι'],
  ['επτα', 'εφτα'],
  ['οκτω', 'οχτω'],
  ['εννεα', 'εννια'],
  ['δεκα'],
  ['εντεκα', 'ενδεκα'],
  ['δωδεκα'],
  ['δεκατρια', 'δεκατρεισ'],
  ['δεκατεσσερα', 'δεκατεσσερισ'],
  ['δεκαπεντε'],
  ['δεκαεξι'],
  ['δεκαεπτα', 'δεκαεφτα'],
  ['δεκαοκτω', 'δεκαοχτω'],
  ['δεκαεννεα', 'δεκαεννια'],
];
const _tens = [
  '',
  '',
  'εικοσι',
  'τριαντα',
  'σαραντα',
  'πενηντα',
  'εξηντα',
  'εβδομηντα',
  'ογδοντα',
  'ενενηντα',
];
const _hundreds = [
  '',
  'εκατ',
  'διακοσι',
  'τριακοσι',
  'τετρακοσι',
  'πεντακοσι',
  'εξακοσι',
  'επτακοσι',
  'οκτακοσι',
  'εννιακοσι',
];

Iterable<String> _spokenIntegers(int value) sync* {
  if (value < 20) {
    yield* _units[value];
    return;
  }
  final List<String> prefixes;
  final int remainder;
  if (value < 100) {
    prefixes = [_tens[value ~/ 10]];
    remainder = value % 10;
  } else if (value < 1000) {
    final stem = _hundreds[value ~/ 100];
    prefixes = value < 200
        ? ['εκατο', 'εκατον']
        : ['${stem}α', '${stem}εσ', '${stem}οι'];
    remainder = value % 100;
  } else {
    final units = value ~/ 1000;
    prefixes = units == 1
        ? ['χιλια', 'μια χιλιαδα']
        : [for (final unit in _units[units]) '$unit χιλιαδεσ'];
    remainder = value % 1000;
  }
  for (final prefix in prefixes) {
    if (remainder == 0) {
      yield prefix;
    } else {
      for (final suffix in _spokenIntegers(remainder)) {
        yield '$prefix $suffix';
      }
    }
  }
}
