import 'package:flutter/material.dart';

/// The phone's position on the map, ownpos: a bold ring around black with
/// a dot at its exact center, and small antlers on top, in the TSD's
/// ownship blue.
class OwnshipSymbol extends StatelessWidget {
  const OwnshipSymbol({super.key});

  /// The TSD's ownship blue, sampled from the DCS AH-64D's display.
  static const Color blue = Color(0xFF2CF0EC);

  /// The side of the square the symbol is drawn in, centered on the
  /// position.
  static const double size = 32;

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(painter: _OwnposPainter());
}

class _OwnposPainter extends CustomPainter {
  const _OwnposPainter();

  /// The ring's radius.
  static const double _ring = 7.5;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final stroke = Paint()
      ..color = OwnshipSymbol.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawCircle(c, _ring, Paint()..color = const Color(0xFF000000))
      ..drawCircle(c, _ring, stroke)
      ..drawCircle(c, 1.75, Paint()..color = OwnshipSymbol.blue);
    // One antler, for the left; the right mirrors it.
    for (final side in [-1.0, 1.0]) {
      Offset at(double x, double y) => c + Offset(side * x, y - 1.5);
      canvas.drawPath(
        Path()
          // The beam, from the ring up and out.
          ..moveTo(at(3, -5.2).dx, at(3, -5.2).dy)
          ..quadraticBezierTo(
            at(7, -9).dx,
            at(7, -9).dy,
            at(6, -14).dx,
            at(6, -14).dy,
          )
          // A tine forward, toward the middle.
          ..moveTo(at(6.3, -10.5).dx, at(6.3, -10.5).dy)
          ..lineTo(at(3.5, -13).dx, at(3.5, -13).dy)
          // A tine out.
          ..moveTo(at(6.8, -8.5).dx, at(6.8, -8.5).dy)
          ..lineTo(at(10.5, -10.5).dx, at(10.5, -10.5).dy),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_OwnposPainter old) => false;
}
