import 'package:flutter/widgets.dart';

/// Which way a route runs, drawn on its line: an open chevron pointing
/// up, in [ink], its stroke as wide as the line.
class RouteChevron extends StatelessWidget {
  const RouteChevron({required this.ink, super.key});

  /// The side of the square it is drawn in.
  static const double size = 14;

  final Color ink;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(size), painter: _ChevronPainter(ink));
}

class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h) = (size.width, size.height);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.15, h * 0.75)
        ..lineTo(w / 2, h * 0.3)
        ..lineTo(w * 0.85, h * 0.75),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        // See the route line's width in map_view.dart.
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.ink != ink;
}
