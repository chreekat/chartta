/// The review window's text for a waypoint. Pure Dart.
library;

import '../geo/declination.dart';
import '../geo/geo.dart';
import '../routes/closing.dart';
import '../routes/plan.dart';
import 'waypoint.dart';

/// The review window's width, in characters.
const int _width = 43;

/// The review window's three lines for [waypoint], laid out in the TSD's
/// columns, with its magnetic bearing on [date], distance from [here]
/// through the places [via], and the planned ETE and ETA from [date] on,
/// if [here] is known. Columns for data not kept yet stay blank.
List<String> reviewLines(
  Waypoint waypoint, {
  required Place? here,
  required DateTime date,
  List<Place> via = const [],
}) {
  final (bearing, distance, times) = switch (here) {
    final here? => () {
      final km = pathKm([here, ...via, waypoint.position]);
      final ete = plannedEte(km);
      return (
        '${headingText(magneticBearing(here, waypoint.position, date))}°M',
        '${km.toStringAsFixed(1)} KM',
        'ETE ${eteText(ete)} ETA ${clockText(date.add(ete))}',
      );
    }(),
    null => ('', '', ''),
  };
  return [
    // Index, identification, label; ETE and ETA.
    '${waypoint.indexText} ${waypoint.type.text.padRight(10)} ${waypoint.label ?? ''}'
            .padRight(24) +
        times.padLeft(_width - 24),
    // Datum and MGRS; magnetic bearing, from [here]; distance.
    '${''.padRight(29)}${bearing.padLeft(5)}${distance.padLeft(_width - 34)}',
    // Latitude and longitude; altitude and distance in NM.
    latLonText(waypoint.position).padRight(_width),
  ];
}

/// [time]'s clock time, HH:MM.
String clockText(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';
