import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:party_battle/game_art.dart';

const games = [
  'Wordplay',
  'Rapid Quiz',
  'Head Guess',
  'Ten Seconds',
  'Charades',
  'Word Rush',
  'Popular Answer',
  'Rank It',
];

void main() {
  testWidgets('repaints a mounted glyph when its color changes', (
    tester,
  ) async {
    const key = ValueKey('glyph');
    final boundaryKey = GlobalKey();
    Future<void> pump(Color color) => tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: boundaryKey,
          child: GameGlyph('Rapid Quiz', key: key, color: color),
        ),
      ),
    );

    await pump(const Color(0xff211638));
    final previous = tester
        .widget<CustomPaint>(find.byType(CustomPaint))
        .painter!;
    await pump(const Color(0xffff0000));
    final updated = tester
        .widget<CustomPaint>(find.byType(CustomPaint))
        .painter!;
    expect(updated.shouldRepaint(previous), isTrue);
    expect(updated.shouldRepaint(updated), isFalse);

    final hasRedPixels = await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      image.dispose();
      return List.generate(data.lengthInBytes ~/ 4, (index) {
        return data.getUint32(index * 4);
      }).contains(0xff0000ff);
    });
    expect(hasRedPixels, isTrue);
  });

  testWidgets('renders glyphs and trophy at their requested dimensions', (
    tester,
  ) async {
    final signatures = <String>{};
    for (final game in games) {
      final raster = await capture(tester, GameGlyph(game, size: 64), 64);
      expect(raster.opaque, greaterThan(200), reason: game);
      expect(raster.edge, 0, reason: game);
      expect(signatures.add(raster.signature), isTrue, reason: game);
    }
    final trophy = await capture(tester, const TournamentArt(), 132);
    expect(trophy.opaque, greaterThan(4000));
    expect(trophy.edge, 0);
    expect(trophy.colors, greaterThan(10));
  });
}

Future<({int opaque, int edge, int colors, String signature})> capture(
  WidgetTester tester,
  Widget art,
  int size,
) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(key: key, child: art),
    ),
  );
  expect(tester.getSize(find.byKey(key)), Size.square(size.toDouble()));
  return (await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    var opaque = 0;
    var edge = 0;
    final colors = <int>{};
    final signature = StringBuffer();
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final pixel = data.getUint32(4 * (y * size + x));
        signature.write(pixel & 0xff);
        if ((pixel & 0xff) == 0) continue;
        opaque++;
        colors.add(pixel);
        if (x == 0 || y == 0 || x == size - 1 || y == size - 1) edge++;
      }
    }
    return (
      opaque: opaque,
      edge: edge,
      colors: colors.length,
      signature: signature.toString(),
    );
  }))!;
}
