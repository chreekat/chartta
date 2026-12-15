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

/// The route points on the way from the phone to the waypoint [index]
/// along [route], as the TSD measures a route point (DCS AH-64D manual,
/// p. 312): to a point ahead, those from the next one on; to one passed,
/// those from the last one passed back. The nearest visit ahead wins, else
/// the nearest passed. None, the way being straight, under a direct route
/// or when [route] does not visit [index].
List<Place> routeVia(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
  int index,
) {
  final leg = navigation.leg;
  if (navigation.direct != null || leg > route.length) return [];
  final ahead = route.indexOf(index, leg);
  final behind = leg > 0 ? route.lastIndexOf(index, leg - 1) : -1;
  final via = switch ((ahead, behind)) {
    (>= 0, _) => route.sublist(leg, ahead),
    (_, >= 0) => route.sublist(behind + 1, leg).reversed,
    _ => const <int>[],
  };
  return [for (final i in via) ?waypointNumbered(waypoints, i)?.position];
}

/// How near the destination counts as there: past its threshold, or from
/// any side at a point with none after it.
const arrivalRadiusKm = 0.02;

/// How far to either side of the destination passing it counts as there.
const passingReachKm = 0.1;

/// [navigation] once the phone moves from [previous] to [here]: there at
/// its destination, a direct route ends, the route going on after its
/// point if the route visits it; otherwise the route moves on to its next
/// point. The phone is there on crossing the point's threshold within
/// [passingReachKm], or within [arrivalRadiusKm] of the point beyond it,
/// as the TSD sequences a route (DCS AH-64D manual, p. 310): see
/// [_threshold]. At a point with none after it, within [arrivalRadiusKm]
/// from any side is there too. Otherwise, without a way in, it is never
/// there.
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
      ? waypointNumbered(waypoints, route[at])?.position
      : null;
  final from =
      switch (navigation.direct) {
        null => positionOf(position - 1),
        _ => null,
      } ??
      navigation.origin;
  final next = position >= 0 ? positionOf(position + 1) : null;
  final near = distanceKm(here, target.position) <= arrivalRadiusKm;
  final there =
      (near && next == null) ||
      switch (from) {
        final from? => switch (_threshold(from, target.position, next)) {
          final threshold? =>
            (previous != null && threshold.crossed(previous, here)) ||
                (near && threshold.beyond(here)),
          null => false,
        },
        null => false,
      };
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

/// The threshold through [point], coming from [from] and going on to
/// [next], if any, as the TSD's for a route point (DCS AH-64D manual,
/// p. 310): on the outside of a turn it is square to the way in; on the
/// inside, it bisects the turn. Without a turn, it is square to the way in
/// on both sides. Null when [from] is at [point].
_Threshold? _threshold(Place from, Place point, Place? next) {
  // Kilometers east and north of [point]: flat enough this close.
  final kmPerLon = _kmPerDegree * cos(point.lat * pi / 180);
  _Vector local(Place p) => _Vector(
    (p.lon - point.lon) * kmPerLon,
    (p.lat - point.lat) * _kmPerDegree,
  );
  final back = local(from).unit;
  if (back == null) return null;
  final left = _Vector(-back.y, back.x);
  final right = _Vector(back.y, -back.x);
  final bisector = switch (next) {
    final next? => switch (local(next).unit) {
      final out? => (out + back).unit,
      null => null,
    },
    null => null,
  };
  return _Threshold(local, back, switch (bisector) {
    // A turn, not straight on nor back.
    final inside? when inside.cross(back).abs() > 1e-6 => [
      inside,
      if (left.dot(inside) < 0) left else right,
    ],
    _ => [left, right],
  });
}

/// A route point's threshold: [rays] from the point, one to each side of
/// the way in, which comes from along [back].
final class _Threshold {
  const _Threshold(this.local, this.back, this.rays);

  /// A place in flat kilometers from the point.
  final _Vector Function(Place) local;

  final _Vector back;
  final List<_Vector> rays;

  /// Whether moving from [previous] to [here] reaches the threshold from
  /// the way in's side, within [passingReachKm] of the point.
  bool crossed(Place previous, Place here) {
    final a = local(previous);
    final b = local(here);
    for (final ray in rays) {
      final behind = ray.cross(back).sign;
      final sideA = ray.cross(a);
      final sideB = ray.cross(b);
      // From the way in's side, ending on the threshold or past it.
      if (sideA * behind <= 0 || sideB * behind > 0) continue;
      final crossing = a + (b - a) * (sideA / (sideA - sideB));
      final along = crossing.dot(ray);
      if (along >= 0 && along <= passingReachKm) return true;
    }
    return false;
  }

  /// Whether [here] is past the threshold, on the side away from the way
  /// in.
  bool beyond(Place here) {
    final b = local(here);
    final side = back.cross(b).sign;
    // On the way in's line: beyond only on the far side of the point.
    if (side == 0) return b.dot(back) < 0;
    final ray = rays.firstWhere((r) => back.cross(r).sign == side);
    return ray.cross(b) * ray.cross(back) < 0;
  }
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
) => waypointNumbered(waypoints, destination(navigation, route));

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
