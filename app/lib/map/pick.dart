/// Which waypoint a tap on the map picks.
library;

import 'package:flutter/painting.dart';
import 'package:maplibre/maplibre.dart' show MapController;

import '../points/waypoint.dart';
import '../ui/label_text.dart';
import '../ui/waypoint_mark.dart';
import 'geographic.dart';

/// The index of the waypoint in [waypoints] whose mark on [map] the tap at
/// [screen] touches, if any; see [waypointAt].
int? waypointOnScreen(
  MapController map,
  List<Waypoint> waypoints,
  Offset screen,
) {
  final at = map.toScreenLocations([
    for (final w in waypoints) w.position.geographic,
  ]);
  return waypointAt([
    for (final (i, w) in waypoints.indexed)
      (
        index: w.index,
        at: at[i],
        symbolSize: WaypointMark.symbolSizeOf(w.type),
        labelWidth: _labelWidth(w),
      ),
  ], screen);
}

/// How far [waypoint]'s drawn label reaches left of it; see
/// WaypointLabel.
double _labelWidth(Waypoint waypoint) {
  final painter = TextPainter(
    text: TextSpan(
      text: waypoint.mapText,
      style: labelText(
        ink: const Color(0x00000000),
        paper: const Color(0x00000000),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final width =
      WaypointMark.symbolSizeOf(waypoint.type) / 2 + 2 + painter.width;
  painter.dispose();
  return width;
}

/// How far outside a mark's symbol or label a finger may land and still
/// pick it.
const double touchSlop = 10;

/// The index of the waypoint whose mark the tap at [tap] touches, given
/// each waypoint's index, screen position, symbol size and label width,
/// the label left of it, in [marks]; the nearest when it touches several,
/// null when none.
int? waypointAt(
  List<({int index, Offset at, double symbolSize, double labelWidth})> marks,
  Offset tap,
) {
  final touched = [
    for (final (:index, :at, :symbolSize, :labelWidth) in marks)
      if ((tap - at).distance <= symbolSize / 2 + touchSlop ||
          Rect.fromLTRB(
            at.dx - labelWidth,
            at.dy - WaypointMark.labelSize.height / 2,
            at.dx,
            at.dy + WaypointMark.labelSize.height / 2,
          ).inflate(touchSlop).contains(tap))
        (index, (tap - at).distance),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return touched.firstOrNull?.$1;
}
