/// Following the route: where navigation heads, and how it moves on.
/// Pure Dart.
library;

import 'dart:math';

import '../geo/declination.dart';
import '../geo/geo.dart';
import '../points/waypoint.dart';

/// Where navigation stands along the route.
final class Navigation {
  const Navigation({this.leg = 0, this.direct, this.origin});

  /// The route position of the next route point; the route's length once
  /// it is done.
  final int leg;

  /// The waypoint a direct route goes to, if one is set.
  final int? direct;

  /// Where the way to the destination starts when no route point comes
  /// before it: the phone's first position once it was set.
  final Place? origin;

  @override
  bool operator ==(Object other) =>
      other is Navigation &&
      other.leg == leg &&
      other.direct == direct &&
      other.origin == origin;

  @override
  int get hashCode => Object.hash(leg, direct, origin);

  @override
  String toString() =>
      'Navigation(leg: $leg, direct: $direct, origin: $origin)';
}

/// The waypoint navigation heads to along [route]: a direct route's, or
/// else the route's next point; null when there is neither.
int? destination(Navigation navigation, List<int> route) =>
    navigation.direct ??
    (navigation.leg < route.length ? route[navigation.leg] : null);

/// How near the destination counts as there, from any side.
const arrivalRadiusKm = 0.03;

/// How far to either side of the destination passing it counts as there.
const passingReachKm = 0.15;

/// [navigation] once the phone moves from [previous] to [here]: there at
/// its destination, a direct route ends, the route going on after its
/// point if the route visits it; otherwise the route moves on to its next
/// point. The phone is there within [arrivalRadiusKm] of it, or on
/// crossing its threshold within [passingReachKm], as the TSD sequences a
/// route: see [_passed].
Navigation arrive(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
  Place? previous,
  Place here,
) {
  final target = _destinationIn(navigation, route, waypoints);
  if (target == null) return navigation;
  // The route position of the destination, if the route visits it.
  final position = switch (navigation.direct) {
    final direct? => route.indexOf(direct),
    null => navigation.leg,
  };
  Place? positionOf(int at) => at >= 0 && at < route.length
      ? waypoints.where((w) => w.index == route[at]).firstOrNull?.position
      : null;
  final from =
      switch (navigation.direct) {
        null => positionOf(position - 1),
        _ => null,
      } ??
      navigation.origin;
  final there =
      distanceKm(here, target.position) <= arrivalRadiusKm ||
      (from != null &&
          previous != null &&
          _passed(
            from,
            target.position,
            position >= 0 ? positionOf(position + 1) : null,
            previous,
            here,
          ));
  if (there) {
    return switch (navigation.direct) {
      final direct? when route.contains(direct) => Navigation(
        leg: route.indexOf(direct) + 1,
      ),
      _? => Navigation(leg: navigation.leg),
      null => Navigation(leg: navigation.leg + 1),
    };
  }
  return from == null
      ? Navigation(leg: navigation.leg, direct: navigation.direct, origin: here)
      : navigation;
}

/// Whether moving from [previous] to [here] passes [point], coming from
/// [from] and going on to [next], if any, as the TSD sequences a route
/// point (DCS AH-64D manual, p. 310): across a threshold through it, within
/// [passingReachKm] of it, from the side [from] is on. On the outside of a
/// turn the threshold is square to the way in; on the inside, it bisects
/// the turn. Without a turn, it is square to the way in on both sides.
bool _passed(Place from, Place point, Place? next, Place previous, Place here) {
  // Kilometers east and north of [point]: flat enough this close.
  final kmPerLon = _kmPerDegree * cos(point.lat * pi / 180);
  _Vector local(Place p) => _Vector(
    (p.lon - point.lon) * kmPerLon,
    (p.lat - point.lat) * _kmPerDegree,
  );
  final back = local(from).unit;
  if (back == null) return false;
  final left = _Vector(-back.y, back.x);
  final right = _Vector(back.y, -back.x);
  final bisector = switch (next) {
    final next? => switch (local(next).unit) {
      final out? => (out + back).unit,
      null => null,
    },
    null => null,
  };
  final thresholds = switch (bisector) {
    // A turn, not straight on nor back.
    final inside? when inside.cross(back).abs() > 1e-6 => [
      inside,
      if (left.dot(inside) < 0) left else right,
    ],
    _ => [left, right],
  };
  final a = local(previous);
  final b = local(here);
  for (final ray in thresholds) {
    final behind = ray.cross(back).sign;
    final sideA = ray.cross(a);
    final sideB = ray.cross(b);
    if (sideA * behind < 0 || sideB * behind >= 0) continue;
    final crossing = a + (b - a) * (sideA / (sideA - sideB));
    final along = crossing.dot(ray);
    if (along >= 0 && along <= passingReachKm) return true;
  }
  return false;
}

/// Kilometers per degree of latitude.
const double _kmPerDegree = 111.32;

/// A flat vector, in kilometers east and north.
extension type const _Vector._((double, double) _xy) {
  const _Vector(double x, double y) : this._((x, y));

  double get x => _xy.$1;
  double get y => _xy.$2;

  _Vector operator +(_Vector o) => _Vector(x + o.x, y + o.y);
  _Vector operator -(_Vector o) => _Vector(x - o.x, y - o.y);
  _Vector operator *(double k) => _Vector(x * k, y * k);
  double dot(_Vector o) => x * o.x + y * o.y;
  double cross(_Vector o) => x * o.y - y * o.x;

  /// This vector scaled to length one; null if it has none.
  _Vector? get unit {
    final length = sqrt(dot(this));
    return length == 0 ? null : this * (1 / length);
  }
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
  origin: navigation.origin,
);

/// [navigation] once the points at route [positions] are removed: still
/// heading to the same route point, or, if it went, to the one after it.
Navigation afterRemoval(Navigation navigation, Iterable<int> positions) =>
    Navigation(
      leg: navigation.leg - positions.where((p) => p < navigation.leg).length,
      direct: navigation.direct,
      origin: navigation.origin,
    );
