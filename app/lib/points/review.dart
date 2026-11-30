/// Reviewing a waypoint: which one a tap picks, and the review window's
/// text. Pure Dart.
library;

import 'dart:math';
import 'dart:ui' show Offset, Rect;

import 'package:maplibre/maplibre.dart' show Geographic;

import 'waypoint.dart';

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

/// The mean radius of the Earth, in kilometers.
const double _earthRadiusKm = 6371.0088;

/// The great-circle distance from [a] to [b], in kilometers.
double distanceKm(Geographic a, Geographic b) {
  double rad(double degrees) => degrees * pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLon = rad(b.lon - a.lon);
  final h =
      pow(sin(dLat / 2), 2) +
      cos(rad(a.lat)) * cos(rad(b.lat)) * pow(sin(dLon / 2), 2);
  return 2 * _earthRadiusKm * asin(sqrt(h));
}

/// The initial great-circle bearing from [a] to [b], in true degrees,
/// from 0 up to 360.
double bearingDegrees(Geographic a, Geographic b) {
  double rad(double degrees) => degrees * pi / 180;
  final dLon = rad(b.lon - a.lon);
  final y = sin(dLon) * cos(rad(b.lat));
  final x =
      cos(rad(a.lat)) * sin(rad(b.lat)) -
      sin(rad(a.lat)) * cos(rad(b.lat)) * cos(dLon);
  return (atan2(y, x) * 180 / pi) % 360;
}

/// The review window's width, in characters.
const int _width = 38;

/// The review window's three lines for [waypoint], laid out in the TSD's
/// columns, with its bearing and distance from [here] if known. Columns for data not
/// kept yet stay blank.
List<String> reviewLines(Waypoint waypoint, {required Geographic? here}) {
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
