import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/credits.dart';

class _SurveyBundle extends CachingAssetBundle {
  _SurveyBundle(this.document);

  final String? document;

  @override
  Future<ByteData> load(String key) async {
    if (key != 'content/el/survey.json' || document == null) {
      throw FlutterError('Asset unavailable');
    }
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(document!)));
  }
}

Future<void> _openCredits(WidgetTester tester, String? document) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DefaultAssetBundle(
        bundle: _SurveyBundle(document),
        child: const CreditsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Survey credits show selectable metadata without answers', (
    tester,
  ) async {
    final sample = {
      'title': 'Historical Survey',
      'url': 'https://example.test/work',
      'author': 'Survey Author',
      'license': 'CC BY 4.0',
      'licenseUrl': 'https://example.test/license',
      'changes': 'Greek translation',
    };
    await _openCredits(
      tester,
      jsonEncode({
        'sources': [
          sample,
          {...sample, 'title': 'Another Survey'},
        ],
        'cards': [
          {'answer': 'Hidden answer'},
        ],
      }),
    );

    expect(find.text('Πηγές και Άδειες'), findsOneWidget);
    for (final value in sample.values) {
      expect(
        find.widgetWithText(SelectableText, value),
        value == sample['title'] ? findsOneWidget : findsNWidgets(2),
      );
    }
    expect(
      find.widgetWithText(SelectableText, 'Another Survey'),
      findsOneWidget,
    );
    expect(find.text('Hidden answer'), findsNothing);
    expect(find.text('Whisper Small · whisper.cpp'), findsOneWidget);
    final licenses = await rootBundle.loadString('native/WHISPER-LICENSES.txt');
    expect(licenses, contains('Copyright (c) 2022 OpenAI'));
    expect(licenses, contains('The ggml authors'));
    expect(licenses, contains('Copyright (c) 2020-present Silero Team'));
    expect(find.text('Άδειες Whisper, Silero και ggml'), findsOneWidget);
    expect(find.textContaining('PB-original-01'), findsOneWidget);
    expect(find.textContaining('PB-original-02'), findsOneWidget);
    for (final source in ['wikidata.org', 'fdc.nal.usda.gov', 'CC0 1.0']) {
      expect(find.textContaining(source), findsOneWidget);
    }
  });

  testWidgets('Long credit URLs fit a narrow screen with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final url = 'https://example.test/${'long-identifier' * 8}';
    await _openCredits(
      tester,
      jsonEncode({
        'sources': [
          {
            'title': 'Historical Survey',
            'url': url,
            'author': 'Survey Author',
            'license': 'CC BY 4.0',
            'licenseUrl': 'https://example.test/license',
            'changes': 'Greek translation',
          },
        ],
      }),
    );
    final source = find.widgetWithText(SelectableText, url);
    await tester.ensureVisible(source);
    expect(source.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final entry in <String, String?>{
    'missing asset': null,
    'bad JSON': '!',
    'missing sources': '{}',
    'invalid source fields': '{"sources":[{"title":5}]}',
  }.entries) {
    testWidgets('Reports ${entry.key} while keeping other credits', (
      tester,
    ) async {
      await _openCredits(tester, entry.value);
      expect(
        find.text('Οι πηγές της έρευνας δεν είναι διαθέσιμες.'),
        findsOneWidget,
      );
      expect(find.textContaining('PB-original-01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Displays an empty source list separately from a load error', (
    tester,
  ) async {
    await _openCredits(tester, '{"sources":[]}');
    expect(find.text('Δεν έχουν καταχωριστεί πηγές έρευνας.'), findsOneWidget);
  });

  testWidgets('Visible credits back button returns to the previous route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DefaultAssetBundle(
                    bundle: _SurveyBundle('{"sources":[]}'),
                    child: const CreditsPage(),
                  ),
                ),
              ),
              child: const Text('Open credits'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open credits'));
    await tester.pumpAndSettle();
    final back = find.byKey(const Key('credits-back'));
    expect(back.hitTestable(), findsOneWidget);
    expect(find.byTooltip('Επιστροφή'), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Open credits'), findsOneWidget);
    expect(find.byType(CreditsPage), findsNothing);
  });

  testWidgets('Main credits route opens Flutter package licenses', (
    tester,
  ) async {
    await _openCredits(tester, '{"sources":[]}');
    final button = find.text('Άδειες λογισμικού');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
