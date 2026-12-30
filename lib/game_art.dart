import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class GameGlyph extends StatelessWidget {
  const GameGlyph(
    this.game, {
    this.size = 32,
    this.color = const Color(0xff211638),
    super.key,
  });

  final String game;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GameGlyphPainter(game, color),
  );
}

class _GameGlyphPainter extends CustomPainter {
  const _GameGlyphPainter(this.game, this.color);

  final String game;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    switch (game) {
      case 'Wordplay':
        canvas.drawPath(
          Path()
            ..moveTo(11, 24)
            ..lineTo(6, 28)
            ..lineTo(6, 22)
            ..cubicTo(4, 21, 3.5, 19, 3.5, 16)
            ..lineTo(3.5, 13)
            ..quadraticBezierTo(3.5, 6, 10.5, 6)
            ..lineTo(21.5, 6)
            ..quadraticBezierTo(28.5, 6, 28.5, 13)
            ..lineTo(28.5, 17)
            ..quadraticBezierTo(28.5, 24, 21.5, 24)
            ..close(),
          ink,
        );
        for (final x in [10.5, 16.0, 21.5]) {
          canvas.drawCircle(Offset(x, 15), 1.55, fill);
        }
      case 'Rapid Quiz':
        canvas.drawPath(
          Path()
            ..moveTo(19, 3)
            ..lineTo(6, 18)
            ..lineTo(15, 18)
            ..lineTo(13, 29)
            ..lineTo(27, 13)
            ..lineTo(18, 13)
            ..close(),
          ink,
        );
        canvas.drawLine(const Offset(6, 7), const Offset(9, 7), ink);
        canvas.drawLine(const Offset(24, 25), const Offset(27, 25), ink);
      case 'Head Guess':
        canvas.save();
        canvas.translate(17, 11);
        canvas.rotate(-0.2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-9, -6.5, 18, 13),
            const Radius.circular(2),
          ),
          ink,
        );
        canvas.drawLine(const Offset(-3.5, 0), const Offset(3.5, 0), ink);
        canvas.restore();
        canvas.drawPath(
          Path()
            ..moveTo(5, 28)
            ..cubicTo(5, 19, 14, 18, 16, 20)
            ..cubicTo(21, 18, 27, 22, 27, 28),
          ink,
        );
      case 'Ten Seconds':
        canvas.drawCircle(const Offset(16, 18), 10.5, ink);
        canvas.drawLine(const Offset(13, 3), const Offset(19, 3), ink);
        canvas.drawLine(const Offset(16, 3), const Offset(16, 7), ink);
        canvas.drawLine(const Offset(24, 9.5), const Offset(26, 7.5), ink);
        canvas.drawPath(
          Path()
            ..moveTo(16, 12.5)
            ..lineTo(16, 18)
            ..lineTo(20, 20),
          ink,
        );
      case 'Charades':
        final hand = Path()
          ..moveTo(6.5, 27)
          ..lineTo(6.5, 23)
          ..lineTo(3.4, 17)
          ..quadraticBezierTo(2.6, 15, 4.5, 14.5)
          ..quadraticBezierTo(6, 14.3, 7, 17)
          ..lineTo(6.4, 9)
          ..quadraticBezierTo(6.4, 6.5, 8.5, 7.1)
          ..quadraticBezierTo(9.7, 7.5, 9.7, 9.3)
          ..lineTo(10, 13)
          ..lineTo(10.3, 7.6)
          ..quadraticBezierTo(10.5, 5.2, 12.2, 5.9)
          ..quadraticBezierTo(13.5, 6.5, 13.5, 8)
          ..lineTo(13.5, 18)
          ..quadraticBezierTo(13.5, 20, 12, 23)
          ..lineTo(12, 27);
        ink.strokeWidth = 2.15;
        canvas.drawPath(hand, ink);
        canvas.save();
        canvas.translate(32, 0);
        canvas.scale(-1, 1);
        canvas.drawPath(hand, ink);
        canvas.restore();
      case 'Word Rush':
        canvas.drawPath(
          Path()
            ..moveTo(8, 11)
            ..lineTo(28, 11)
            ..moveTo(23, 6)
            ..lineTo(28, 11)
            ..lineTo(23, 16)
            ..moveTo(24, 22)
            ..lineTo(4, 22)
            ..moveTo(9, 17)
            ..lineTo(4, 22)
            ..lineTo(9, 27),
          ink,
        );
        canvas.drawLine(const Offset(4, 11), const Offset(4.5, 11), ink);
        canvas.drawLine(const Offset(27.5, 22), const Offset(28, 22), ink);
      case 'Popular Answer':
        for (final (x, y) in [(4.0, 16.0), (12.0, 7.0), (20.0, 12.0)]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(x, y, x + 8, 27),
              const Radius.circular(1.8),
            ),
            ink,
          );
        }
      case 'Rank It':
        canvas.drawPath(
          Path()
            ..moveTo(4, 27)
            ..lineTo(4, 23)
            ..lineTo(12, 23)
            ..lineTo(12, 19)
            ..lineTo(20, 19)
            ..lineTo(20, 15)
            ..lineTo(28, 15)
            ..lineTo(28, 27)
            ..close()
            ..moveTo(6, 16)
            ..lineTo(19, 4)
            ..moveTo(13, 4)
            ..lineTo(19, 4)
            ..lineTo(19, 10),
          ink,
        );
      default:
        canvas.drawCircle(const Offset(16, 16), 10, ink);
        canvas.drawCircle(const Offset(16, 16), 2, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GameGlyphPainter oldDelegate) =>
      oldDelegate.game != game || oldDelegate.color != color;
}

class TournamentArt extends StatelessWidget {
  const TournamentArt({this.size = 132, super.key});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _TournamentPainter());
}

class _TournamentPainter extends CustomPainter {
  const _TournamentPainter();

  static const outline = Color(0xff27113e);
  static const shade = Color(0xffff9a35);
  static const shine = Color(0xffffef9a);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 132, size.height / 132);

    for (final (x, y, angle, color) in [
      (25.0, 19.0, -0.5, const Color(0xfffbc84c)),
      (106.0, 20.0, 0.6, const Color(0xff75f2c5)),
      (16.0, 80.0, -0.5, const Color(0xffff85bb)),
      (118.0, 74.0, 0.65, const Color(0xffffcf50)),
      (106.0, 109.0, -0.55, const Color(0xffff86be)),
      (31.0, 107.0, 0.55, const Color(0xff75f2c5)),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-2, -4.5, 4, 9),
          const Radius.circular(1.6),
        ),
        Paint()..color = color,
      );
      canvas.restore();
    }

    _sparkle(canvas, const Offset(16, 43), 9);
    _sparkle(canvas, const Offset(116, 44), 8);
    _sparkle(canvas, const Offset(20, 98), 5);
    _sparkle(canvas, const Offset(115, 93), 4.5);

    canvas.save();
    canvas.translate(66, 64);
    canvas.rotate(math.pi / 20);
    canvas.translate(-66, -64);

    final leftHandle = Path()
      ..moveTo(42, 39)
      ..lineTo(31, 39)
      ..quadraticBezierTo(30, 59, 49, 64)
      ..lineTo(48, 57)
      ..quadraticBezierTo(38, 53, 38, 45)
      ..lineTo(44, 45)
      ..close();
    final rightHandle = Path()
      ..moveTo(89, 39)
      ..lineTo(101, 39)
      ..quadraticBezierTo(102, 59, 83, 64)
      ..lineTo(84, 57)
      ..quadraticBezierTo(94, 53, 94, 45)
      ..lineTo(87, 45)
      ..close();
    final stem = Path()
      ..moveTo(60, 68)
      ..lineTo(72, 68)
      ..lineTo(72, 78)
      ..quadraticBezierTo(72, 84, 80, 87)
      ..lineTo(80, 91)
      ..lineTo(52, 91)
      ..lineTo(52, 87)
      ..quadraticBezierTo(60, 84, 60, 78)
      ..close();
    final base = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(44, 90, 44, 15),
          const Radius.circular(4),
        ),
      );
    final cup = Path()
      ..moveTo(41, 28)
      ..lineTo(91, 28)
      ..lineTo(88, 52)
      ..cubicTo(87, 67, 78, 75, 66, 75)
      ..cubicTo(54, 75, 45, 67, 44, 52)
      ..close();

    for (final shape in [leftHandle, rightHandle, stem, base, cup]) {
      final shadow = shape.shift(const Offset(3.5, 5.5));
      _shape(
        canvas,
        shadow,
        const Color(0xff371d62),
        border: const Color(0xff371d62),
        width: 4.5,
      );
    }

    _shape(canvas, leftHandle, const Color(0xffffce4d), width: 3.2);
    _shape(canvas, rightHandle, shade, width: 3.2);
    _shape(canvas, stem, shade, width: 3.4);
    _shape(canvas, base, const Color(0xff573474), width: 4);

    final face = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.85, -0.8),
        end: Alignment(0.9, 0.65),
        colors: [Color(0xffffed84), Color(0xffffc344), Color(0xffff932e)],
        stops: [0, 0.52, 1],
      ).createShader(const Rect.fromLTWH(41, 28, 50, 47));
    canvas.drawPath(cup, face);
    final side = Path()
      ..moveTo(83, 33)
      ..lineTo(88, 33)
      ..lineTo(85, 54)
      ..quadraticBezierTo(83, 70, 67, 73)
      ..quadraticBezierTo(77, 67, 79, 56)
      ..close();
    canvas.drawPath(side, Paint()..color = const Color(0xffed7629));
    canvas.drawPath(
      cup,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4,
    );

    final lip = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(38, 24, 56, 10),
          const Radius.circular(4),
        ),
      );
    _shape(canvas, lip, const Color(0xffffd559), width: 3.6);

    final paleLine = Paint()
      ..color = shine
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.8;
    canvas.drawLine(const Offset(44, 28.5), const Offset(85, 28.5), paleLine);
    canvas.drawPath(
      Path()
        ..moveTo(48.5, 40)
        ..lineTo(50, 53)
        ..quadraticBezierTo(50.5, 58, 53, 61),
      paleLine,
    );
    canvas.drawLine(
      const Offset(51, 96),
      const Offset(80, 96),
      Paint()
        ..color = const Color(0xffa77abd)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.5,
    );

    final star = Path();
    for (var point = 0; point < 10; point++) {
      final angle = -math.pi / 2 + math.pi * point / 5;
      final radius = point.isEven ? 12.0 : 5.7;
      final x = 66 + math.cos(angle) * radius;
      final y = 52.5 + math.sin(angle) * radius;
      if (point == 0) {
        star.moveTo(x, y);
      } else {
        star.lineTo(x, y);
      }
    }
    star.close();
    _shape(
      canvas,
      star.shift(const Offset(0.8, 1.4)),
      const Color(0xffd77b29),
      border: const Color(0xffd77b29),
      width: 2,
    );
    _shape(
      canvas,
      star,
      const Color(0xfffff2a9),
      border: const Color(0xff7c451f),
      width: 1.8,
    );

    canvas.restore();
    _sparkle(canvas, const Offset(89, 27), 6);
    canvas.restore();
  }

  void _sparkle(Canvas canvas, Offset center, double radius) {
    final x = center.dx;
    final y = center.dy;
    final inner = radius * 0.22;
    final ray = Path()
      ..moveTo(x, y - radius)
      ..quadraticBezierTo(x + inner, y - inner, x + radius * 0.8, y)
      ..quadraticBezierTo(x + inner, y + inner, x, y + radius)
      ..quadraticBezierTo(x - inner, y + inner, x - radius * 0.8, y)
      ..quadraticBezierTo(x - inner, y - inner, x, y - radius)
      ..close();
    canvas.drawPath(ray, Paint()..color = const Color(0xfffff8f6));
  }

  void _shape(
    Canvas canvas,
    Path path,
    Color fill, {
    Color border = outline,
    required double width,
  }) {
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TournamentPainter oldDelegate) => false;
}
