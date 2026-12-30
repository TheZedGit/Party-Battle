import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/judge_rules.dart';

void main() {
  test('normalizes Greek marks, final sigma and token boundaries', () {
    expect(normalizeSpeech(' Άγιος, νικόλαος! '), 'αγιοσ νικολαοσ');
    expect(normalizeSpeech('…'), isEmpty);
  });

  test('matches whole targets and aliases without duplicate examples', () {
    expect(
      matchingSpeechExamples('Ο Άγιος, Νικόλαος και θαλασσοπούλι', [
        'Άγιος Νικόλαος',
        'ΑΓΙΟΣ ΝΙΚΟΛΑΟΣ',
        'Θάλασσα',
      ]),
      {'αγιοσ νικολαοσ'},
    );
    expect(matchingSpeechExamples('μία λέξη', ['']), isEmpty);
  });

  test('Wordplay matches listed Greek forms to the selected original term', () {
    for (final form in ['ρόδα', 'ΡΟΔΕΣ', 'ροδάκι', 'δίροδο']) {
      expect(matchingWordplayTerms('Είπα: $form!', ['ρόδα']), {'ροδα'});
    }
    expect(
      matchingWordplayTerms('ρόδι προδίροδο αγνώστου', ['ρόδα', '…']),
      isEmpty,
    );
    expect(matchingWordplayTerms('είπα ρόδες', ['κάρτα μνήμης']), isEmpty);
    expect(matchingWordplayTerms('κάτι άγνωστο', ['άγνωστο']), {'αγνωστο'});
    expect(matchingSpeechExamples('Είπα ρόδες!', ['ρόδα']), isEmpty);
  });

  test('Ambiguous forms require a distinguishing article', () {
    expect(matchingWordplayTerms('κάνει περίεργους ήχους', ['ηχώ']), isEmpty);
    expect(matchingWordplayTerms('βόρειο σέλας', ['σέλα']), isEmpty);
    expect(matchingWordplayTerms('της ηχούς', ['ηχώ']), {'ηχω'});
    expect(matchingWordplayTerms('της σέλας', ['σέλα']), {'σελα'});
  });
  test('Wordplay matches whole listed phrases once per original term', () {
    expect(
      matchingWordplayTerms('Κάρτες, μνήμης και ΡΟΔΕΣ δίροδο!', [
        'ρόδα',
        'ΡΟΔΑ',
        'κάρτα μνήμης',
      ]).toList(),
      ['ροδα', 'καρτα μνημησ'],
    );
    expect(
      matchingWordplayTerms('κάρτες καλής μνήμης', ['κάρτα μνήμης']),
      isEmpty,
    );
  });

  test('quiz requires the complete answer or a complete alias', () {
    expect(matchesQuizAnswer('η Αθήνα', ['Αθήνα', 'Athens']), isFalse);
    expect(matchesQuizAnswer('athens!', ['Αθήνα', 'Athens']), isTrue);
    expect(matchesQuizAnswer('Αθήνα και κάτι άλλο', ['Αθήνα']), isFalse);
    expect(matchesQuizAnswer('…', ['']), isFalse);
  });

  test('Ten Seconds counts the longest match in each spoken span', () {
    const examples = ['τένις', 'τένις παραλίας'];
    expect(countableSpeechExamples('τένις παραλίας', examples), {
      'τενισ παραλιασ',
    });
    expect(countableSpeechExamples('τένις και τένις παραλίας', examples), {
      'τενισ',
      'τενισ παραλιασ',
    });
    expect(countableSpeechExamples('τένις παραλίας τένις', examples), {
      'τενισ παραλιασ',
      'τενισ',
    });
  });

  test('numeric quiz accepts complete Greek integer readings only', () {
    expect(matchesQuizAnswer('είκοσι ένα', ['21']), isTrue);
    expect(matchesQuizAnswer('διακόσιες σαράντα τρεις', ['243']), isTrue);
    expect(matchesQuizAnswer('χίλια εννιακόσια σαράντα', ['1940']), isTrue);
    expect(matchesQuizAnswer('μείον πέντε', ['-5']), isTrue);
    expect(matchesQuizAnswer(' -5 ', ['-5']), isTrue);
    expect(matchesQuizAnswer('5', ['-5']), isFalse);
    expect(matchesQuizAnswer('μάλλον είκοσι ένα', ['21']), isFalse);
    expect(matchesQuizAnswer('είκοσι δύο', ['21']), isFalse);
  });
}
