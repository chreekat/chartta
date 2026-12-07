/// The review window's text for a waypoint. Pure Dart.
library;

import '../geo/declination.dart';
import '../geo/geo.dart';
import 'waypoint.dart';

/// The review window's width, in characters.
const int _width = 38;

/// The review window's three lines for [waypoint], laid out in the TSD's
/// columns, with its magnetic bearing on [date] and distance from [here]
/// if known. Columns for data not kept yet stay blank.
List<String> reviewLines(
  Waypoint waypoint, {
  required Place? here,
  required DateTime date,
}) {
  final (bearing, distance) = switch (here) {
    final here? => (
      '${headingText(magneticBearing(here, waypoint.position, date))}°M',
      '${distanceKm(here, waypoint.position).toStringAsFixed(1)} KM',
    ),
    null => ('', ''),
  };
  return [
    // Index, identification, label; ETE and ETA.
    '${waypoint.indexText} ${waypoint.type.text.padRight(10)} ${waypoint.label ?? ''}'
        .padRight(_width),
    // Datum and MGRS; magnetic bearing, from [here]; distance.
    '${''.padRight(24)}${bearing.padLeft(5)}${distance.padLeft(_width - 29)}',
    // Latitude and longitude; altitude and distance in NM.
    latLonText(waypoint.position).padRight(_width),
  ];
}
