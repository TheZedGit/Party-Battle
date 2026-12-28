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
