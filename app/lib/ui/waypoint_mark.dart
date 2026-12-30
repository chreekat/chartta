import 'package:flutter/material.dart';

import '../modes/mode.dart' show KeyDisplay;
import '../points/waypoint.dart' show PointType;
import 'label_text.dart';

/// How a waypoint is drawn on the map: its type's symbol at its position
/// and its label left of it, in the soft keys' ink on their paper.
abstract final class WaypointMark {
  /// The side of the square a plain waypoint's ring is drawn in: about
  /// half ownpos's width, as on the TSD.
  static const double symbolSize = 10;

  /// The side of the square [type]'s symbol is drawn in: a pictogram
  /// needs twice the ring's to read.
  static double symbolSizeOf(PointType type) => switch (type) {
    PointType.waypoint => symbolSize,
    PointType.parking ||
    PointType.start ||
    PointType.rest ||
    PointType.night ||
    PointType.end => 2 * symbolSize,
  };

  /// The box the label is laid out in, its right edge at the waypoint.
  static const Size labelSize = Size(96, 18);
}

/// A waypoint's symbol for its [type]: a plain waypoint's bold ink ring
/// around the background color, or a hollow pictogram in ink: PARKING the
/// European parking sign, START an arrow out of a ring, BREAK a cup, NIGHT STOP a tent, END
/// an arrow into a ring.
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
      PointType.parking ||
      PointType.start ||
      PointType.rest ||
      PointType.night ||
      PointType.end => CustomPaint(
        painter: _PictogramPainter(
          type: type,
          ink: scheme.onSurface,
          paper: scheme.surface,
        ),
      ),
    };
  }
}

class _PictogramPainter extends CustomPainter {
  const _PictogramPainter({
    required this.type,
    required this.ink,
    required this.paper,
  });

  final PointType type;
  final Color ink;
  final Color paper;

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
    // Each closed outline is drawn hollow, as the TSD's: [paper] inside,
    // the map around it.
    void outline(Path path, [Paint? line]) => canvas
      ..drawPath(path, Paint()..color = paper)
      ..drawPath(path, line ?? stroke);
    final arrowLine = Paint()
      ..color = ink
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.miter;
    switch (type) {
      case PointType.parking:
        // The European parking sign: a bold P in a rounded square.
        outline(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(w * 0.1, h * 0.1, w * 0.9, h * 0.9),
              Radius.circular(w * 0.12),
            ),
          ),
        );
        canvas.drawPath(
          Path()
            // Proportioned after the road sign's.
            ..moveTo(w * 0.354, h * 0.78)
            ..lineTo(w * 0.354, h * 0.27)
            ..lineTo(w * 0.54, h * 0.27)
            ..arcToPoint(
              Offset(w * 0.54, h * 0.495),
              radius: Radius.circular(h * 0.1125),
            )
            ..lineTo(w * 0.354, h * 0.495),
          Paint()
            ..color = ink
            ..strokeWidth = w * 0.1
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.miter,
        );
      case PointType.start:
        // An arrow leaving a ring.
        outline(
          Path()..addOval(
            Rect.fromCircle(center: Offset(w * 0.24, h / 2), radius: w * 0.17),
          ),
        );
        outline(_arrow(from: w * 0.45, to: w * 0.95, h: h), arrowLine);
      case PointType.end:
        // An arrow entering a ring.
        outline(
          Path()..addOval(
            Rect.fromCircle(center: Offset(w * 0.76, h / 2), radius: w * 0.17),
          ),
        );
        outline(_arrow(from: w * 0.05, to: w * 0.55, h: h), arrowLine);
      case PointType.rest:
        // A cup with a handle on its right.
        canvas.drawArc(
          Rect.fromLTRB(w * 0.55, h * 0.38, w * 0.9, h * 0.66),
          -1.4,
          2.8,
          false,
          stroke,
        );
        outline(
          Path()
            ..moveTo(w * 0.15, h * 0.3)
            ..lineTo(w * 0.7, h * 0.3)
            ..lineTo(w * 0.62, h * 0.82)
            ..lineTo(w * 0.23, h * 0.82)
            ..close(),
        );
      case PointType.night:
        // A tent, its door open at the bottom.
        outline(
          Path()
            ..moveTo(w * 0.08, h * 0.85)
            ..lineTo(w * 0.5, h * 0.15)
            ..lineTo(w * 0.92, h * 0.85)
            ..close(),
        );
        canvas.drawPath(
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

  /// The paging arrow's shape, pointing right from [from] to [to] across
  /// the middle of [h].
  static Path _arrow({
    required double from,
    required double to,
    required double h,
  }) {
    final (top, bottom) = (h * 0.25, h * 0.75);
    final neck = to - (bottom - top) * 0.75;
    return Path()
      ..moveTo(from, h * 0.4)
      ..lineTo(neck, h * 0.4)
      ..lineTo(neck, top)
      ..lineTo(to, h / 2)
      ..lineTo(neck, bottom)
      ..lineTo(neck, h * 0.6)
      ..lineTo(from, h * 0.6)
      ..close();
  }

  @override
  bool shouldRepaint(_PictogramPainter old) =>
      old.type != type || old.ink != ink || old.paper != paper;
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
      KeyDisplay.disabled ||
      KeyDisplay.entering => (scheme.onSurface, scheme.surface),
    };
    return Padding(
      padding: EdgeInsets.only(right: WaypointMark.symbolSizeOf(type) / 2 + 2),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          text,
          style: labelText(ink: ink, paper: paper),
        ),
      ),
    );
  }
}
