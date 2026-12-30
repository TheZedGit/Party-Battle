import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/hub.dart';

void main() {
  for (final dark in [true, false]) {
    testWidgets(
      'Gallery choices work in narrow and wide layouts (dark=$dark)',
      (t) async {
        addTearDown(() => t.binding.setSurfaceSize(null));
        String? picked;
        for (final size in [
          const Size(320, 568),
          const Size(390, 844),
          const Size(900, 600),
        ]) {
          await t.binding.setSurfaceSize(size);
          await t.pumpWidget(
            MaterialApp(
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(size.width == 320 ? 2 : 1),
                  disableAnimations: true,
                ),
                child: GameGallery(
                  available: (_) => true,
                  select: (_, game) => picked = game.title,
                  tournament: (_) => picked = 'tour',
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Παιχνίδια'), findsOneWidget);
          expect(t.takeException(), isNull);
          for (final name in ['tournament', ...games.map((g) => g.title)]) {
            final target = find.byKey(Key(name));
            await t.ensureVisible(target);
            await t.pumpAndSettle();
            expect(t.getSize(target).height, greaterThanOrEqualTo(48));
            await t.tap(target);
            await t.pumpAndSettle();
            expect(picked, name == 'tournament' ? 'tour' : name);
          }
          expect(t.takeException(), isNull);
        }
      },
    );
  }
}
