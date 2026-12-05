import 'package:flutter/material.dart';

import '../modes/mode.dart' show KeyDisplay;
import '../points/waypoint.dart' show PointType;
import 'label_text.dart';

/// How a waypoint is drawn on the map: its type's symbol at its position
/// and its label beside it, in the soft keys' ink on their paper.
abstract final class WaypointMark {
  /// The side of the square a plain waypoint's ring is drawn in: about
  /// half ownpos's width, as on the TSD.
  static const double symbolSize = 10;

  /// The side of the square [type]'s symbol is drawn in: a pictogram
  /// needs twice the ring's to read.
  static double symbolSizeOf(PointType type) => switch (type) {
    PointType.waypoint => symbolSize,
    PointType.start || PointType.rest || PointType.night => 2 * symbolSize,
  };

  /// The box the label is laid out in, its left edge at the waypoint.
  static const Size labelSize = Size(96, 18);
}

/// A waypoint's symbol for its [type]: a plain waypoint's bold ink ring
/// around the background color, or a pictogram in ink on a backdrop of
/// the background color: START a flag, BREAK a cup, NIGHT STOP a tent.
class WaypointSymbol extends StatelessWidget {
  const WaypointSymbol({this.type = PointType.waypoint, super.key});

  final PointType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (type) {
      PointType.waypoint => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.surface,
          border: Border.all(color: scheme.onSurface, width: 3.25),
        ),
      ),
      PointType.start || PointType.rest || PointType.night => DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(3),
        ),
        child: CustomPaint(
          painter: _PictogramPainter(type: type, ink: scheme.onSurface),
        ),
      ),
    };
  }
}

class _PictogramPainter extends CustomPainter {
  const _PictogramPainter({required this.type, required this.ink});

  final PointType type;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h) = (size.width, size.height);
    final stroke = Paint()
      ..color = ink
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = ink;
    switch (type) {
      case PointType.start:
        // A pole, its flag flying right from the top.
        canvas
          ..drawLine(
            Offset(w * 0.3, h * 0.12),
            Offset(w * 0.3, h * 0.9),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(w * 0.3, h * 0.12)
              ..lineTo(w * 0.82, h * 0.3)
              ..lineTo(w * 0.3, h * 0.5)
              ..close(),
            fill,
          );
      case PointType.rest:
        // A cup with a handle on its right.
        canvas
          ..drawPath(
            Path()
              ..moveTo(w * 0.15, h * 0.3)
              ..lineTo(w * 0.7, h * 0.3)
              ..lineTo(w * 0.62, h * 0.82)
              ..lineTo(w * 0.23, h * 0.82)
              ..close(),
            stroke,
          )
          ..drawArc(
            Rect.fromLTRB(w * 0.55, h * 0.38, w * 0.9, h * 0.66),
            -1.4,
            2.8,
            false,
            stroke,
          );
      case PointType.night:
        // A tent, its door open at the bottom.
        canvas
          ..drawPath(
            Path()
              ..moveTo(w * 0.08, h * 0.85)
              ..lineTo(w * 0.5, h * 0.15)
              ..lineTo(w * 0.92, h * 0.85)
              ..close(),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(w * 0.5, h * 0.48)
              ..lineTo(w * 0.36, h * 0.85)
              ..lineTo(w * 0.64, h * 0.85)
              ..close(),
            fill,
          );
      case PointType.waypoint:
        break;
    }
  }

  @override
  bool shouldRepaint(_PictogramPainter old) =>
      old.type != type || old.ink != ink;
}

/// A waypoint's label, on a backdrop the size of its glyphs, drawn as
/// [display] says.
class WaypointLabel extends StatelessWidget {
  const WaypointLabel({
    required this.text,
    this.type = PointType.waypoint,
    this.display = KeyDisplay.plain,
    super.key,
  });

  final String text;

  /// The waypoint's type, whose symbol the label keeps clear of.
  final PointType type;
  final KeyDisplay display;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (ink, paper) = switch (display) {
      KeyDisplay.inverse => (scheme.surface, scheme.onSurface),
      KeyDisplay.plain ||
      KeyDisplay.boxed ||
      KeyDisplay.partial ||
      KeyDisplay.disabled => (scheme.onSurface, scheme.surface),
    };
    return Padding(
      padding: EdgeInsets.only(left: WaypointMark.symbolSizeOf(type) / 2 + 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: labelText(ink: ink, paper: paper),
        ),
      ),
    );
  }
}
