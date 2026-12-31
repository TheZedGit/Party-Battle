import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/wordplay_hypotheses.dart';

void main() {
  test('keeps the original exact primary term ahead of a curated match', () {
    expect(
      matchWordplayHypotheses('ποδήλατα και ΘΑΛΑΣΣΑ', [
        'ποδήλατο',
        'Θάλασσα',
      ])?.term,
      'Θάλασσα',
    );
  });

  test('prefers a curated primary match over alternate agreement', () {
    expect(
      matchWordplayHypotheses(
        'ποδήλατα',
        ['Θάλασσα', 'ποδήλατο'],
        alternatives: ['η θάλασσα', 'στη θάλασσα'],
      )?.term,
      'ποδήλατο',
    );
  });

  test('accepts distinct alternatives agreeing on a whole Greek term', () {
    expect(
      matchWordplayHypotheses(
        'άλλη πρόταση',
        ['Πέντε', 'Θάλασσα'],
        alternatives: ['τα ΠΕΝΤΕ.', 'είδα πέντε'],
      ),
      (term: 'Πέντε', fromAlternatives: true),
    );
  });

  test('rejects missing, duplicate, malformed and disagreeing hypotheses', () {
    for (final alternatives in [
      null,
      'οι πέντε',
      ['οι πέντε'],
      ['οι πέντε', 'ΟΙ ΠΈΝΤΕ!'],
      ['πέντε', '…'],
      ['πέντε', 5],
      ['πέντε', 'ήλιος'],
      ['οι πέντε', 'τα πέντε', 'είδα πέντε'],
    ]) {
      expect(
        matchWordplayHypotheses('άλλες λέξεις', [
          'Πέντε',
          'Ήλιος',
        ], alternatives: alternatives),
        isNull,
        reason: alternatives.toString(),
      );
    }
    expect(
      matchWordplayHypotheses(
        '…',
        ['Πέντε'],
        alternatives: ['οι πέντε', 'τα πέντε'],
      ),
      isNull,
    );
    expect(
      matchWordplayHypotheses(
        'άλλες λέξεις',
        ['Πέντε'],
        alternatives: ['ΆΛΛΕΣ ΛΈΞΕΙΣ!', 'τα πέντε'],
      ),
      isNull,
    );
  });

  test(
    'alternatives require an active exact Greek term of sufficient length',
    () {
      for (final (term, first, second) in [
        ('ρόδα', 'η ρόδα', 'μια ρόδα'),
        ('ποδήλατο', 'τα ποδήλατα', 'είδα ποδήλατα'),
        ('Θάλασσα', 'η θαλασσοπούλι', 'ένα θαλασσοπούλι'),
        ('apple', 'an apple', 'the apple'),
        ('μήλο5', 'το μήλο5', 'ένα μήλο5'),
      ]) {
        expect(
          matchWordplayHypotheses(
            'άλλες λέξεις',
            [term],
            alternatives: [first, second],
          ),
          isNull,
          reason: term,
        );
      }
    },
  );
}
