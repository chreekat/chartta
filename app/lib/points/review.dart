/// The review window's text for a waypoint. Pure Dart.
library;

import '../geo/declination.dart';
import '../geo/geo.dart';
import '../routes/closing.dart';
import '../routes/plan.dart';
import 'waypoint.dart';

/// The review window's width, in characters.
const int _width = 35;

/// The review window's three lines for [waypoint], laid out in the TSD's
/// columns, with its magnetic bearing on [date], distance from [here] and
/// the planned ETE and ETA from [date] on, if [here] is known, and its
/// [elevation] in meters, if known. Columns for data not kept yet stay
/// blank.
List<String> reviewLines(
  Waypoint waypoint, {
  required Place? here,
  required DateTime date,
  double? elevation,
}) {
  final measures = _measures(waypoint, here, date, const []);
  return [
    _headline(waypoint, measures),
    // Datum and MGRS; magnetic bearing, from [here]; distance.
    '${''.padRight(_width - 14)}${measures.bearing.padLeft(5)}'
        '${measures.distance.padLeft(9)}',
    // Latitude and longitude; altitude.
    '${latLonText(waypoint.position).padRight(_width - 9)}'
        '${(elevation == null ? '' : '${elevation.round()} M').padLeft(9)}',
  ];
}

/// The ROUTE sub-page's cut-down review window for [waypoint], as the
/// TSD's on its RTE sub-page: [reviewLines]' first line, then only the
/// distance from [here] through the places [via].
List<String> routeReviewLines(
  Waypoint waypoint, {
  required Place? here,
  required DateTime date,
  List<Place> via = const [],
}) {
  final measures = _measures(waypoint, here, date, via);
  return [
    _headline(waypoint, measures),
    // Distance.
    measures.distance.padLeft(_width),
    // Distance in NM.
    ''.padRight(_width),
  ];
}

/// What a review measures from [here] to [waypoint] through [via]: the
/// magnetic bearing, straight, on [date]; the distance; the planned ETE
/// and ETA. All blank without [here].
_Measures _measures(
  Waypoint waypoint,
  Place? here,
  DateTime date,
  List<Place> via,
) => switch (here) {
  final here? => () {
    final km = pathKm([here, ...via, waypoint.position]);
    final ete = plannedEte(km);
    return (
      bearing:
          '${headingText(magneticBearing(here, waypoint.position, date))}°M',
      distance: '${km.toStringAsFixed(1)} KM',
      times: 'ETE ${eteText(ete)} ETA ${clockText(date.add(ete))}',
    );
  }(),
  null => (bearing: '', distance: '', times: ''),
};

/// A review's first line: index, the type's code as the TSD's
/// identification, label; ETE and ETA.
String _headline(Waypoint waypoint, _Measures measures) =>
    '${waypoint.indexText} ${waypoint.type.code} ${waypoint.label ?? ''}'
        .padRight(16) +
    measures.times.padLeft(_width - 16);

typedef _Measures = ({String bearing, String distance, String times});

/// [time]'s clock time, HH:MM.
String clockText(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// The review window of the point to be numbered [indexText], before it
/// is placed: its number, its data still to come, as on the TSD.
List<String> nextPointLines(String indexText) => [
  '$indexText ...'.padRight(_width),
  ''.padRight(_width),
  ''.padRight(_width),
];
