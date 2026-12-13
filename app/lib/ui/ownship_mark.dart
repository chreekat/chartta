import 'package:flutter/material.dart';

import '../tracking/tracking.dart';

/// The phone's position on the map, ownpos: a bold ring around black with
/// a dot at its exact center, and small antlers on top, in the TSD's
/// ownship blue; hollow and faded when the position is [Freshness.stale].
class OwnshipSymbol extends StatelessWidget {
  const OwnshipSymbol({this.freshness = Freshness.live, super.key});

  final Freshness freshness;

  /// The TSD's ownship blue, sampled from the DCS AH-64D's display; the
  /// one chrome color HUE leaves alone.
  static const Color blue = Color(0xFF2CF0EC);

  /// The side of the square the symbol is drawn in, centered on the
  /// position.
  static const double size = 32;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _OwnposPainter(freshness));
}

class _OwnposPainter extends CustomPainter {
  const _OwnposPainter(this.freshness);

  final Freshness freshness;

  /// The ring's radius.
  static const double _ring = 7.5;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ink = switch (freshness) {
      Freshness.live => OwnshipSymbol.blue,
      Freshness.stale => OwnshipSymbol.blue.withValues(alpha: 0.5),
    };
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawCircle(
        c,
        _ring,
        Paint()
          ..color = switch (freshness) {
            Freshness.live => const Color(0xFF000000),
            Freshness.stale => const Color(0x00000000),
          },
      )
      ..drawCircle(c, _ring, stroke)
      ..drawCircle(c, 1.75, Paint()..color = ink);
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
  bool shouldRepaint(_OwnposPainter old) => old.freshness != freshness;
}
