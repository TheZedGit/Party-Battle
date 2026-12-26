import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';

const _assetPath = 'content/el/rush.json';

class _RushBundle extends CachingAssetBundle {
  _RushBundle(this.cards);

  final List<Map<String, Object>> cards;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        _assetPath: [
          {'asset': _assetPath},
        ],
      })!;
    }
    if (key != _assetPath) throw StateError('Unexpected asset $key');
    return ByteData.sublistView(
      Uint8List.fromList(
        utf8.encode(jsonEncode({'game': 'Word Rush', 'cards': cards})),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (profile, required, letters) in [
    ('Casual', 30, 0),
    ('Standard', 20, 5),
    ('Competitive', 12, 7),
  ]) {
    test('$profile counts distinct qualifying Greek examples', () async {
      const alphabet = 'αβγδεζηθικλμνξοπρστυφχψω';
      final wordLength = letters == 0 ? 3 : letters;
      final examples = [
        for (var index = 0; index < required - 1; index++)
          '${alphabet[index ~/ alphabet.length]}'
              '${alphabet[index % alphabet.length]}'
              '${'α' * (wordLength - 2)}',
      ];
      final prefix = 'ω' * (wordLength - 2);
      final lastExample = '${prefix}ά- ς';
      final sameExample = '${prefix.toUpperCase()}Α\u0301- Σ';
      final tooShort = "${'ω' * (letters > 0 ? letters - 1 : 0)} - ! abc123";

      Map<String, Object> card(String id, List<String> examples) => {
        'id': id,
        'category': 'Everyday Life',
        'examples': examples,
      };

      final bank = await Catalog.load(
        bundle: _RushBundle([
          card('short', [...examples, tooShort]),
          card('duplicate', [
            ...examples.take(required - 2),
            lastExample,
            sameExample,
          ]),
          card('eligible', [...examples, lastExample]),
        ]),
      );

      expect(bank.draw('Word Rush', profile).map((row) => row['id']), [
        'eligible',
      ]);
    });
  }
}
