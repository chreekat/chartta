/// The review window's text for a waypoint. Pure Dart.
library;

import '../geo/geo.dart';
import 'waypoint.dart';

/// The review window's width, in characters.
const int _width = 38;

/// The review window's three lines for [waypoint], laid out in the TSD's
/// columns, with its bearing and distance from [here] if known. Columns for data not
/// kept yet stay blank.
List<String> reviewLines(Waypoint waypoint, {required LatLon? here}) {
  final (bearing, distance) = switch (here) {
    final here? => (
      '${(bearingDegrees(here, waypoint.position).round() % 360).toString().padLeft(3, '0')}°',
      '${distanceKm(here, waypoint.position).toStringAsFixed(1)} KM',
    ),
    null => ('', ''),
  };
  return [
    // Index, identification, free text; ETE and ETA.
    '${waypoint.ident}    ${waypoint.freeText ?? ''}'.padRight(_width),
    // Datum and MGRS; bearing, from [here]; distance.
    '${''.padRight(24)}${bearing.padLeft(4)}${distance.padLeft(_width - 28)}',
    // Latitude and longitude; altitude and distance in NM.
    '${_angle(waypoint.position.lat, 'N', 'S', 2)} '
            '${_angle(waypoint.position.lon, 'E', 'W', 3)}'
        .padRight(_width),
  ];
}

/// [degrees] as hemisphere, whole degrees padded to [digits], and minutes
/// to the hundredth.
String _angle(double degrees, String positive, String negative, int digits) {
  final hundredths = (degrees.abs() * 6000).round();
  final whole = (hundredths ~/ 6000).toString().padLeft(digits, '0');
  final minutes = (hundredths % 6000 / 100).toStringAsFixed(2);
  return '${degrees < 0 ? negative : positive}$whole $minutes';
}
