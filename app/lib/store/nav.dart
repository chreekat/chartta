/// The navigation data the app saves, as stored documents. Pure Dart.
library;

import '../geo/geo.dart';
import '../points/waypoint.dart';
import '../routes/route.dart';

// The stored names of the point types, fixed whatever the code calls
// them.
const _types = {
  'waypoint': PointType.waypoint,
  'parking': PointType.parking,
  'start': PointType.start,
  'rest': PointType.rest,
  'night': PointType.night,
  'end': PointType.end,
};

/// A waypoint as read, and the members of its document this build did not
/// understand, which it leaves alone.
typedef ReadWaypoint = ({Waypoint waypoint, Set<String> notUnderstood});

/// The waypoint numbered [index] that [doc] holds; null when its core, the
/// position every version writes, does not read, the document being
/// damaged. A label or type it does not understand leaves the waypoint
/// unnamed or plain, and is named in its notUnderstood.
ReadWaypoint? waypointFrom(int index, Map<String, Object?> doc) {
  final (lat, lon) = (doc['lat'], doc['lon']);
  if (lat is! num || lon is! num || lat.abs() > 90 || lon.abs() > 180) {
    return null;
  }
  final notUnderstood = <String>{};
  String? label;
  switch (doc['label']) {
    case null:
      break;
    case final String text:
      label = text;
    default:
      notUnderstood.add('label');
  }
  var type = PointType.waypoint;
  switch (doc['type']) {
    case null:
      break;
    case final String name when _types.containsKey(name):
      type = _types[name]!;
    default:
      notUnderstood.add('type');
  }
  return (
    waypoint: Waypoint(
      index: index,
      position: Place(lat: lat.toDouble(), lon: lon.toDouble()),
      label: label,
      type: type,
    ),
    notUnderstood: notUnderstood,
  );
}

/// [waypoint] as its stored document; an unnamed one's label null.
Map<String, Object?> waypointDoc(Waypoint waypoint) => {
  'lat': waypoint.position.lat,
  'lon': waypoint.position.lon,
  'label': waypoint.label,
  'type': _types.entries.firstWhere((e) => e.value == waypoint.type).key,
};

/// The route [doc] holds, as waypoint numbers in order; empty when its
/// core, that list, does not read, the document being damaged.
List<int> routeFrom(Map<String, Object?> doc) => switch (doc['points']) {
  final List<Object?> points when points.every((p) => p is int) =>
    points.cast<int>(),
  _ => const [],
};

/// [route] as its stored document.
Map<String, Object?> routeDoc(List<int> route) => {'points': route};

/// The routes in [docs], by name, current at [current].
Routes routesFrom(Map<String, Map<String, Object?>> docs, {int current = 0}) =>
    Routes(
      sequences: [
        for (final name in routeNames)
          switch (docs[name]) {
            final doc? => routeFrom(doc),
            null => const [],
          },
      ],
      current: current,
    );

/// [routes] as stored documents, by name.
Map<String, Map<String, Object?>> routeDocs(Routes routes) => {
  for (final (i, name) in routeNames.indexed)
    name: routeDoc(routes.sequences[i]),
};
