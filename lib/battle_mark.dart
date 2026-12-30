import 'package:material_ui/material_ui.dart';

/// Two cards facing off, with the same geometry on the launcher and in-app.
class BattleMark extends StatelessWidget {
  const BattleMark({super.key, this.size = 56});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const BattlePainter());
}

class BattlePainter extends CustomPainter {
  const BattlePainter({
    this.tile = false,
    this.rounded = false,
    this.scale = 1,
  });
  final bool tile, rounded;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120, size.height / 120);
    const bounds = Rect.fromLTWH(0, 0, 120, 120);
    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, Radius.circular(rounded ? 30 : 0)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff904dff), Color(0xff6327cd), Color(0xff421994)],
          ).createShader(bounds),
      );
    }
    canvas.translate(60, 60);
    canvas.scale(scale);
    canvas.translate(-60, -60);
    const ink = Color(0xff231044);
    final fill = Paint();
    final edge = Paint()
      ..color = ink
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    void rival(bool flip) {
      canvas.save();
      if (flip) {
        canvas.translate(120, 0);
        canvas.scale(-1, 1);
      }
      canvas.translate(34, 61);
      canvas.rotate(-0.23);
      final card = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-23, -30, 46, 60),
        const Radius.circular(11),
      );
      canvas.drawRRect(card.shift(const Offset(0, 4)), fill..color = ink);
      canvas.drawRRect(
        card,
        fill..color = Color(flip ? 0xffff5898 : 0xff23bfbd),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-22, -29, 44, 51),
          const Radius.circular(10),
        ),
        fill..color = Color(flip ? 0xffff91c2 : 0xff62f5d6),
      );
      canvas.drawRRect(card, edge);
      canvas.drawPath(
        Path()
          ..moveTo(-15, -17)
          ..quadraticBezierTo(-15, -22, -9, -22)
          ..lineTo(-4, -22),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xbbffffff)
          ..strokeWidth = 3,
      );
      for (final x in [-12.0, 0.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - 3.8, -7, 7.6, 17),
            const Radius.circular(4),
          ),
          fill..color = ink,
        );
      }
      canvas.restore();
    }

    rival(false);
    rival(true);
    final bolt = Path()
      ..moveTo(72, 10)
      ..lineTo(42, 63)
      ..lineTo(56, 63)
      ..lineTo(47, 108)
      ..lineTo(78, 51)
      ..lineTo(64, 51)
      ..close();
    canvas.drawPath(bolt.shift(const Offset(0, 3)), fill..color = ink);
    canvas.drawPath(bolt, fill..color = const Color(0xffffd339));
    canvas.drawPath(
      Path()
        ..moveTo(70, 13)
        ..lineTo(44, 59)
        ..lineTo(55, 59)
        ..close(),
      fill..color = const Color(0xffffee98),
    );
    canvas.drawPath(bolt, edge..strokeWidth = 4.5);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BattlePainter old) =>
      tile != old.tile || rounded != old.rounded || scale != old.scale;
}
