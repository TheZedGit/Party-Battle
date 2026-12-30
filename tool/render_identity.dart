// Run from the repository root with flutter test tool/render_identity.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:party_battle/battle_mark.dart';

Uint8List u32(int n) => (ByteData(4)..setUint32(0, n)).buffer.asUint8List();

// Store the App Store icon as RGB, with no alpha channel even for opaque pixels.
Uint8List rgbPng(Uint8List rgba, int side) {
  final png = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String tag, List<int> data) {
    final payload = [...ascii.encode(tag), ...data];
    var crc = 0xffffffff;
    for (final byte in payload) {
      crc ^= byte;
      for (int i = 0; i < 8; i++) {
        crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
      }
    }
    png
      ..add(u32(data.length))
      ..add(payload)
      ..add(u32(crc ^ 0xffffffff));
  }

  chunk('IHDR', [...u32(side), ...u32(side), 8, 2, 0, 0, 0]);
  final pixels = Uint8List(side * (1 + 3 * side));
  var pos = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    if (i % (4 * side) == 0) pos++;
    if (rgba[i + 3] != 255) throw StateError('Non-opaque tile');
    pixels[pos++] = rgba[i];
    pixels[pos++] = rgba[i + 1];
    pixels[pos++] = rgba[i + 2];
  }
  chunk('IDAT', zlib.encode(pixels));
  chunk('IEND', []);
  return png.takeBytes();
}

Future<void> render(
  String name,
  int size, {
  bool alpha = false,
  bool tile = true,
  double scale = 1,
}) async {
  final rec = ui.PictureRecorder();
  BattlePainter(
    tile: tile,
    rounded: alpha && tile,
    scale: scale,
  ).paint(ui.Canvas(rec), ui.Size.square(size.toDouble()));
  final pic = rec.endRecording();
  final image = await pic.toImage(size, size);
  final bytes = (await image.toByteData(
    format: alpha ? ui.ImageByteFormat.png : ui.ImageByteFormat.rawRgba,
  ))!.buffer.asUint8List();
  image.dispose();
  pic.dispose();
  final f = File(name);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(alpha ? bytes : rgbPng(bytes, size));
}

void main() {
  test('Render original launch artwork for every platform', () async {
    const ios = 'ios/Runner/Assets.xcassets';
    const icons = '$ios/AppIcon.appiconset';
    final entries = jsonDecode(
      File('$icons/Contents.json').readAsStringSync(),
    )['images'];
    for (final e in entries) {
      final n =
          double.parse(e['size'].split('x').first) * int.parse(e['scale'][0]);
      await render('$icons/${e['filename']}', n.round(), scale: 0.91);
    }
    for (int n = 1; n <= 3; n++) {
      await render(
        '$ios/LaunchImage.imageset/LaunchImage${n == 1 ? '' : '@${n}x'}.png',
        160 * n,
        alpha: true,
        tile: false,
      );
    }
    const res = 'android/app/src/main/res';
    for (final e in {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    }.entries) {
      await render(
        '$res/mipmap-${e.key}/ic_launcher.png',
        e.value,
        alpha: true,
        scale: 0.90,
      );
      await render(
        '$res/drawable-${e.key}/party_mark.png',
        e.value * 108 ~/ 48,
        alpha: true,
        tile: false,
        scale: 0.64,
      );
    }
    for (final n in [192, 512]) {
      await render('web/icons/Icon-$n.png', n, scale: 0.91);
      await render('web/icons/Icon-maskable-$n.png', n, scale: 0.78);
    }
    await render('web/favicon.png', 48, scale: 0.95);
  });
}
