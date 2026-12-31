import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/voice_score.dart';

const trial = {
  'positive': 'ποδήλατο',
  'negative': 'κράνος',
  'reference': 'Ένα ΠΟΔΗΛΑΤΟ!',
};

void main() {
  test('reference labels are exact normalized terms in deck order', () {
    expect(
      scoreVoiceRequest(
        {
          'refs': ['ΡΟΔΑ, ΠΟΔΗΛΑΤΟ, ρόδα, δύο, ΚΡΑΝΗ', 'Κόκκινο-μήλο!'],
        },
        ['ποδήλατο', 'ρόδα', 'ΡΟΔΑ', 'δύο', 'κράνος', 'κόκκινο μήλο'],
      ),
      [
        ['ποδήλατο', 'ρόδα'],
        ['κόκκινο μήλο'],
      ],
    );
  });

  test('production matcher scores curated forms and ignores near matches', () {
    expect(
      scoreVoiceRequest(
        {
          'trials': [
            {...trial, 'heard': 'ΠΟΔΗΛΑΤΟ, ΚΡΑΝΗ'},
            {...trial, 'heard': 'ποδήλατος κρανοσ'},
            {...trial, 'heard': 'ποδήλατοποδήλατο κράνοσα'},
            {...trial, 'heard': '...'},
            trial,
            {...trial, 'heard': ''},
          ],
        },
        ['ποδήλατο', 'κράνος'],
      ),
      [
        {
          'hit': true,
          'alarm': true,
          'silent': false,
          'exact': true,
          'exactNegative': false,
          'referenceHit': true,
        },
        {
          'hit': false,
          'alarm': true,
          'silent': false,
          'exact': false,
          'exactNegative': true,
          'referenceHit': true,
        },
        {
          'hit': false,
          'alarm': false,
          'silent': false,
          'exact': false,
          'exactNegative': false,
          'referenceHit': true,
        },
        for (var index = 0; index < 3; index++)
          {
            'hit': false,
            'alarm': false,
            'silent': true,
            'exact': false,
            'exactNegative': false,
            'referenceHit': true,
          },
      ],
    );
  });

  test('exact phrase matching handles dropped words and punctuation', () {
    const phraseTrial = {
      'positive': 'κόκκινο μήλο',
      'negative': 'μπλε ποδήλατο',
      'reference': 'Ένα ΚΟΚΚΙΝΟ-ΜΗΛΟ!',
    };
    expect(
      scoreVoiceRequest(
        {
          'trials': [
            {...phraseTrial, 'heard': 'Μήλο, μπλε-ποδήλατο.'},
            {...phraseTrial, 'heard': 'ΚΟΚΚΙΝΟ-ΜΗΛΟ, ποδήλατο.'},
          ],
        },
        ['κόκκινο μήλο', 'μπλε ποδήλατο'],
      ),
      [
        {
          'hit': false,
          'alarm': true,
          'silent': false,
          'exact': false,
          'exactNegative': true,
          'referenceHit': true,
        },
        {
          'hit': true,
          'alarm': false,
          'silent': false,
          'exact': true,
          'exactNegative': false,
          'referenceHit': true,
        },
      ],
    );
  });

  test('invalid trials are rejected with a fixed message', () {
    for (final invalid in [
      {...trial, 'reference': 'Ένα ποδήλατο και κράνη'},
      {...trial, 'reference': 'Ένα ποδήλατο και κράνος'},
      {...trial, 'reference': 'Ένα ποδηλατάκι'},
      {...trial, 'positive': 'λέξη'},
      {...trial, 'negative': 'λέξη'},
      {...trial, 'heard': 3},
    ]) {
      expect(
        () => scoreVoiceRequest(
          {
            'trials': [invalid],
          },
          ['ποδήλατο', 'κράνος'],
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Invalid voice scoring request.',
          ),
        ),
      );
    }
  });

  test(
    'reads the real deck and processes UTF-8 JSON through the I/O adapter',
    () async {
      final deck = await File('content/el/wordplay.json').readAsString();
      final requests = [
        (
          {
            'refs': ['Ρόδα, ποδήλατο, σέλα και κράνη'],
          },
          [
            ['ποδήλατο', 'σέλα', 'ρόδα'],
          ],
        ),
        (
          {
            'absent': [
              {'negative': 'κράνος', 'reference': 'με κράνη'},
              {'negative': 'κράνος', 'reference': 'με κράνοσα'},
            ],
          },
          [false, true],
        ),
        (
          {
            'trials': [
              {...trial, 'heard': 'Κράνη'},
            ],
          },
          [
            {
              'hit': false,
              'alarm': true,
              'silent': false,
              'exact': false,
              'exactNegative': false,
              'referenceHit': true,
            },
          ],
        ),
      ];
      for (final (request, expected) in requests) {
        final output = await scoreVoiceJson(
          Stream.value(utf8.encode(jsonEncode(request))),
          deck,
        );
        expect(jsonDecode(output), expected);
      }
      await expectLater(
        scoreVoiceJson(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'trials': [
                  {...trial, 'reference': 'ιδιωτικό κείμενο'},
                ],
              }),
            ),
          ),
          deck,
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.source,
            'source',
            isNull,
          ),
        ),
      );
    },
  );
}
