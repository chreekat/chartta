import 'package:flutter/material.dart';

/// A crosshair marking the map's center: ink arms outlined in paper, open
/// in the middle so the spot itself stays visible.
class Crosshair extends StatelessWidget {
  const Crosshair({super.key});

  /// The span of the arms.
  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: CustomPaint(
        size: const Size.square(size),
        painter: _CrosshairPainter(
          ink: scheme.onSurface,
          paper: scheme.surface,
        ),
      ),
    );
  }
}

class _CrosshairPainter extends CustomPainter {
  _CrosshairPainter({required this.ink, required this.paper});

  final Color ink;
  final Color paper;

  /// The radius of the open middle.
  static const double gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final arms = [
      (c.translate(-r, 0), c.translate(-gap, 0)),
      (c.translate(gap, 0), c.translate(r, 0)),
      (c.translate(0, -r), c.translate(0, -gap)),
      (c.translate(0, gap), c.translate(0, r)),
    ];
    for (final (color, width) in [(paper, 6.0), (ink, 2.0)]) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.square;
      for (final (a, b) in arms) {
        canvas.drawLine(a, b, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.ink != ink || old.paper != paper;
}
