import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/wordplay_hypotheses.dart';

void main() {
  test('prefers an exact term over an earlier curated form', () {
    expect(
      matchWordplayText('ποδήλατα και ΘΑΛΑΣΣΑ', ['ποδήλατο', 'θάλασσα']),
      'θάλασσα',
    );
  });

  test('uses curated forms when no exact term is heard', () {
    expect(
      matchWordplayText('έχει πολλά ποδήλατα', ['θάλασσα', 'ποδήλατο']),
      'ποδήλατο',
    );
  });

  test('rejects substrings and terms absent from the current card', () {
    expect(matchWordplayText('ποδήλατα και θαλασσοπούλι', ['θάλασσα']), isNull);
  });
}
