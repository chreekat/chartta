/// Which waypoint a tap on the map picks.
library;

import 'dart:ui' show Offset, Rect;

import 'package:maplibre/maplibre.dart' show MapController;

import '../points/waypoint.dart';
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
    for (final (i, w) in waypoints.indexed) (w.index, at[i]),
  ], screen);
}

/// How far from a waypoint's mark a finger may land and still pick it.
const double touchSlop = 24;

/// The width of the mark's label, right of its position.
const double labelWidth = 96;

/// The index of the waypoint whose mark the tap at [tap] touches, given
/// each waypoint's index and screen position in [marks]; the nearest when
/// it touches several, null when none.
int? waypointAt(List<(int, Offset)> marks, Offset tap) {
  final touched = [
    for (final (index, at) in marks)
      if ((tap - at).distance <= touchSlop ||
          Rect.fromLTRB(
            at.dx,
            at.dy - touchSlop,
            at.dx + labelWidth,
            at.dy + touchSlop,
          ).contains(tap))
        (index, (tap - at).distance),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return touched.firstOrNull?.$1;
}
