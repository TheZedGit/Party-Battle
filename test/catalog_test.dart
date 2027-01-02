import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/catalog.dart';
import 'package:party_battle/credits.dart';
import 'package:party_battle/game.dart';
import 'package:party_battle/hub.dart';
import 'package:party_battle/lan/board.dart';
import 'package:party_battle/lan/bridge.dart';
import 'package:party_battle/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class _QuizBundle extends CachingAssetBundle {
  _QuizBundle(this.cards);

  static const path = 'content/el/quiz-test.json';
  final List<Map<String, Object>> cards;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        path: [
          {'asset': path},
        ],
      })!;
    }
    if (key != path) throw StateError('Unexpected asset: $key');
    final json = jsonEncode({'game': 'Rapid Quiz', 'cards': cards});
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(json)));
  }
}

Map<String, Object> _quizCard(
  String id,
  String level,
  String pattern, {
  String category = 'Everyday Life',
  String period = 'Timeless',
}) => {
  'id': id,
  'level': level,
  'pattern': pattern,
  'category': category,
  'period': period,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'fresh quiz cards favor knowledge and cycle arithmetic within each level',
    () async {
      final bank = await Catalog.load(
        bundle: _QuizBundle([
          for (var i = 0; i < 5; i++) _quizCard('k$i', 'Easy', 'knowledge'),
          _quizCard('m1', 'Medium', 'knowledge'),
          _quizCard('m2', 'Medium', 'knowledge'),
          _quizCard('m3', 'Medium', 'knowledge'),
          _quizCard('m4', 'Medium', 'add'),
          _quizCard('h1', 'Hard', 'add'),
          _quizCard('h2', 'Hard', 'divide'),
          _quizCard('h3', 'Hard', 'add'),
          _quizCard('e1', 'Expert', 'knowledge'),
          for (final pattern in ['add', 'divide', 'multiply'])
            for (var i = 0; i < 2; i++)
              _quizCard('$pattern-$i', 'Easy', pattern),
        ]),
      );
      final cards = bank.draw('Rapid Quiz', 'Standard');
      List<Object?> patterns(String level) => [
        for (final card in cards)
          if (card['level'] == level) card['pattern'],
      ];

      final easy = patterns('Easy');
      // One sum after every four knowledge questions.
      expect(easy.take(4), everyElement('knowledge'));
      expect(easy[4], isNot('knowledge'));
      expect(easy[5], 'knowledge');
      final numeric = easy.where((pattern) => pattern != 'knowledge').toList();
      expect(numeric.take(3), unorderedEquals(['add', 'divide', 'multiply']));
      expect(numeric.skip(3), unorderedEquals(['add', 'divide', 'multiply']));
      expect(patterns('Medium'), [
        'knowledge',
        'knowledge',
        'knowledge',
        'add',
      ]);
      expect(patterns('Hard').take(2), unorderedEquals(['add', 'divide']));
      expect(patterns('Hard').last, 'add');
      expect(patterns('Expert'), ['knowledge']);
    },
  );

  test(
    'quiz alternation uses filtered fresh cards before history in reveal order',
    () async {
      final bank = await Catalog.load(
        bundle: _QuizBundle([
          _quizCard('k1', 'Easy', 'knowledge'),
          _quizCard('k2', 'Easy', 'knowledge'),
          _quizCard('add', 'Easy', 'add'),
          _quizCard('repeat-knowledge', 'Easy', 'knowledge'),
          _quizCard('repeat-numeric', 'Easy', 'divide'),
          _quizCard(
            'excluded-category',
            'Easy',
            'multiply',
            category: 'Sports',
          ),
          _quizCard('excluded-period', 'Easy', 'knowledge', period: '2000s'),
        ]),
      );
      bank.restoreHistory({'repeat-numeric': 2, 'repeat-knowledge': 1});
      final cards = bank.draw(
        'Rapid Quiz',
        'Standard',
        categories: {'Everyday Life'},
        filters: const ContentFilters(period: ContentPeriod.timeless),
      );
      expect(cards.map((card) => card['pattern']), [
        'knowledge',
        'knowledge',
        'add',
        'knowledge',
        'divide',
      ]);
      expect(cards.skip(3).map((card) => card['id']), [
        'repeat-knowledge',
        'repeat-numeric',
      ]);
    },
  );
  test('a Rank It match never repeats a topic while others exist', () async {
    final bank = await Catalog.load();
    final categories = catalogCategoryOptions.toList();
    for (var run = 0; run < 24; run++) {
      // Every second match follows another one with the same choices.
      final match = run ~/ 2;
      if (run.isEven) bank.restoreHistory({});
      final cards = bank.draw(
        'Rank It',
        catalogProfiles[match % 3],
        categories: {for (var i = 0; i < 3; i++) categories[(match + i) % 8]},
      );
      // The match takes the first two cards of every level.
      final taken = [
        for (final level in ['Easy', 'Medium', 'Hard', 'Expert'])
          ...cards.where((card) => card['level'] == level).take(2),
      ];
      expect(taken, hasLength(8));
      expect(taken.map((card) => card['topic']).toSet(), hasLength(8));
      taken.forEach(bank.mark);
    }
  });
  test('Rank It keeps topics apart after every card was played', () async {
    final bank = await Catalog.load();
    for (final profile in catalogProfiles) {
      bank.restoreHistory({});
      final all = bank.draw('Rank It', profile)..shuffle();
      all.forEach(bank.mark);
      final cards = bank.draw('Rank It', profile);
      final taken = [
        for (final level in ['Easy', 'Medium', 'Hard', 'Expert'])
          ...cards.where((card) => card['level'] == level).take(2),
      ];
      expect(taken.map((card) => card['topic']).toSet(), hasLength(8));
    }
  });
  test('Rank It is ready for either origin in every category triple', () async {
    final bank = await Catalog.load();
    final all = catalogCategoryOptions.toList();
    for (final profile in catalogProfiles) {
      for (final origin in ContentOrigin.values) {
        for (var i = 0; i < 6; i++)
          for (var j = i + 1; j < 7; j++)
            for (var k = j + 1; k < 8; k++)
              expect(
                bank.ready(
                  'Rank It',
                  profile,
                  categories: {all[i], all[j], all[k]},
                  filters: ContentFilters(origin: origin),
                ),
                isTrue,
                reason: '$profile $origin ${all[i]} ${all[j]} ${all[k]}',
              );
      }
    }
  });
  test('real bundles cover all profiles, fresh before repeats', () async {
    final bank = await Catalog.load();
    for (final p in ['Casual', 'Standard', 'Competitive']) {
      for (final entry in {
        'Rapid Quiz': 512,
        'Rank It': 36,
        'Head Guess': {'Casual': 56, 'Standard': 58, 'Competitive': 57}[p]!,
        'Ten Seconds': 50,
        'Charades': 61,
        'Word Rush': 22,
        'Popular Answer': {'Casual': 10, 'Standard': 11, 'Competitive': 8}[p]!,
      }.entries) {
        final cards = bank.draw(entry.key, p);
        expect(cards.length, entry.value, reason: '${entry.key} $p');
        expect(bank.ready(entry.key, p), entry.value > 0);
        if (cards.isNotEmpty) {
          bank.mark(cards.first);
          expect(bank.draw(entry.key, p).last['id'], cards.first['id']);
        }
      }
    }
  });
  test('bundled surveys support their period, origin and categories', () async {
    final catalog = await Catalog.load();
    const game = 'Popular Answer';
    const published = ContentFilters(
      origin: ContentOrigin.international,
      period: ContentPeriod.years2010,
    );
    for (final profile in catalogProfiles) {
      final cards = catalog.draw(game, profile, filters: published);
      // Two matches of four boards without a repeat.
      expect(cards.length, greaterThanOrEqualTo(8));
      expect(
        catalog.ready(game, profile, categories: {'Everyday Life'}),
        isTrue,
      );
      expect(
        cards.map((card) => card['category']),
        everyElement(isIn(['Everyday Life', 'Food & Drinks'])),
      );
      for (final filters in [
        const ContentFilters(origin: ContentOrigin.greek),
        const ContentFilters(period: ContentPeriod.timeless),
      ]) {
        expect(catalog.ready(game, profile, filters: filters), isFalse);
      }
    }
  });
  testWidgets('all playable games reach a table and can exit', (t) async {
    t.view.physicalSize = const Size(375, 667);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final deck = Deck.fromJson(
      (await t.runAsync(
        () => rootBundle.loadString('content/el/wordplay.json'),
      ))!,
    );
    final bank = (await t.runAsync(() => Catalog.load()))!;
    await t.pumpWidget(PartyBattle(deck: deck, catalog: bank));
    Future<void> tap(String id) async {
      final f = find.byKey(Key(id));
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    final credits = find.byKey(const Key('credits'));
    await t.ensureVisible(credits);
    await t.pumpAndSettle();
    await t.tap(credits);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(CreditsPage), findsOneWidget);
    await t.tap(find.byKey(const Key('credits-back')));
    await t.pumpAndSettle();
    expect(find.byType(CreditsPage), findsNothing);
    for (final game in [
      'Head Guess',
      'Rapid Quiz',
      'Rank It',
      'Charades',
      'Word Rush',
      'Ten Seconds',
      'Popular Answer',
    ]) {
      await tap(game);
      if (game == 'Popular Answer') {
        await tap('content-origin');
        await t.tap(find.text('Ελληνικό').last);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('setup-block-reason')), findsOneWidget);
        expect(
          t.widget<FilledButton>(find.byKey(const Key('continue'))).onPressed,
          isNull,
        );
        await tap('content-origin');
        await t.tap(find.text('Και τα δύο').last);
        await t.pumpAndSettle();
      }
      await tap('continue');
      await tap('play');
      expect(find.byKey(const Key('leave')), findsOneWidget);
      if (game == 'Popular Answer') {
        final session = t
            .widget<SessionTable>(find.byType(SessionTable))
            .session;
        LanFrame projection() => t.widget<LanFrame>(find.byType(LanFrame));
        Future<void> tapLabel(String label) async {
          final button = find.text(label);
          await t.ensureVisible(button);
          await t.tap(button);
          await t.pumpAndSettle();
        }

        Future<void> enterAnswer(String value) async {
          await tapLabel('Δόθηκε απάντηση');
          await t.enterText(find.byType(TextField), value);
          await tapLabel('Έλεγχος');
        }

        for (final (round, card) in session.cards.take(4).indexed) {
          expect(find.text('Πίνακας ${round + 1} / 4'), findsOneWidget);
          expect(projection().prompt, isNull);
          expect(projection().secret, isNull);
          await t.ensureVisible(find.text('Έναρξη'));
          await t.tap(find.text('Έναρξη'));
          await t.pump();
          await t.pump(const Duration(seconds: 3));
          expect(find.text(card['question'] as String), findsOneWidget);
          final rows = card['rows'] as List;
          String shown(int i) => projection().board!.items[i].label;
          Iterable<String> opened() => projection().board!.items
              .where((item) => item.right == true)
              .map((item) => item.label);
          String aliasOrLabel(int i) {
            final aliases = rows[i]['aliases'] as List;
            return (aliases.isEmpty ? rows[i]['label'] : aliases.first)
                as String;
          }

          expect(shown(0), LanItem.hidden);
          expect(projection().board!.title, card['question']);
          expect(projection().secret, isNull);
          expect(opened(), isEmpty);
          expect(projection().judgeSecret, isNull);
          await enterAnswer(aliasOrLabel(0));
          expect(
            find.textContaining('Θέση 1 · ${rows[0]['label']} · +5'),
            findsOneWidget,
          );
          expect(shown(1), LanItem.hidden);
          expect(opened(), [rows[0]['label']]);
          await enterAnswer(rows[0]['label'] as String);
          await tapLabel('Κλέψιμο');
          await enterAnswer(aliasOrLabel(1));
          expect(t.testTextInput.isVisible, isFalse);
          expect(find.text('Ανασκόπηση'), findsOneWidget);
          expect(shown(4), rows[4]['label']);
          expect(opened(), [rows[0]['label'], rows[1]['label']]);
          expect(
            find.textContaining('${card['author']} · ${card['source']}'),
            findsOneWidget,
          );
          await tapLabel('Κλείδωμα σκορ');
        }
        expect(find.text('Ισοπαλία!'), findsOneWidget);
        expect(find.text('18'), findsNWidgets(2));
        await tapLabel('Επιλογή παιχνιδιού');
        expect(find.byKey(const Key('Popular Answer')), findsOneWidget);
        continue;
      }
      await tap('leave');
      await tap('confirm-exit');
      expect(find.byKey(Key(game)), findsOneWidget);
    }
    await tap('Wordplay');
    expect(find.byKey(const Key('new-game')), findsOneWidget);
  });
}
