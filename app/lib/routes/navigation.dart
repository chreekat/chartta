/// Following the route: where navigation heads, and how it moves on.
/// Pure Dart.
library;

import '../geo/declination.dart';
import '../geo/geo.dart';
import '../points/waypoint.dart';

/// Where navigation stands along the route.
final class Navigation {
  const Navigation({this.leg = 0, this.direct});

  /// The route position of the next route point; the route's length once
  /// it is done.
  final int leg;

  /// The waypoint a direct route goes to, if one is set.
  final int? direct;

  @override
  bool operator ==(Object other) =>
      other is Navigation && other.leg == leg && other.direct == direct;

  @override
  int get hashCode => Object.hash(leg, direct);

  @override
  String toString() => 'Navigation(leg: $leg, direct: $direct)';
}

/// The waypoint navigation heads to along [route]: a direct route's, or
/// else the route's next point; null when there is neither.
int? destination(Navigation navigation, List<int> route) =>
    navigation.direct ??
    (navigation.leg < route.length ? route[navigation.leg] : null);

/// How near the destination counts as there.
const arrivalRadiusKm = 0.05;

/// [navigation] once the phone is at [here]: arrived at its destination, a
/// direct route ends, the route going on after its point if the route
/// visits it; otherwise the route moves on to its next point.
Navigation arrive(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
  Place here,
) {
  final target = _destinationIn(navigation, route, waypoints);
  if (target == null || distanceKm(here, target.position) > arrivalRadiusKm) {
    return navigation;
  }
  return switch (navigation.direct) {
    final direct? when route.contains(direct) => Navigation(
      leg: route.indexOf(direct) + 1,
    ),
    _? => Navigation(leg: navigation.leg),
    null => Navigation(leg: navigation.leg + 1),
  };
}

/// The magnetic bearing on [date] from [here] to navigation's destination,
/// in degrees; null without either.
double? commandHeading(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
  Place? here,
  DateTime date,
) => switch ((here, _destinationIn(navigation, route, waypoints))) {
  (final here?, final target?) => magneticBearing(here, target.position, date),
  _ => null,
};

Waypoint? _destinationIn(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
) => switch (destination(navigation, route)) {
  final index? => waypoints.where((w) => w.index == index).firstOrNull,
  null => null,
};

/// [navigation] once a point is inserted into the route at [position]:
/// still heading to the same route point, unless the point went in its
/// place, between the phone and it, and so comes next.
Navigation afterInsert(Navigation navigation, int position) => Navigation(
  leg: position < navigation.leg ? navigation.leg + 1 : navigation.leg,
  direct: navigation.direct,
);

/// [navigation] once the points at route [positions] are removed: still
/// heading to the same route point, or, if it went, to the one after it.
Navigation afterRemoval(Navigation navigation, Iterable<int> positions) =>
    Navigation(
      leg: navigation.leg - positions.where((p) => p < navigation.leg).length,
      direct: navigation.direct,
    );
