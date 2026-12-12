/// How the routes are marked on the map: how bright each line is, and
/// the chevrons that show which way the current one runs. Pure Dart.
library;

import 'dart:math';

import '../geo/geo.dart';

/// How bright a route's line is drawn, as a fraction of the ink.
enum LineIntensity {
  full(1),
  partial(0.5),
  dim(0.3);

  const LineIntensity(this.alpha);

  final double alpha;
}

/// How bright the current route and the other routes are drawn: the
/// levels filled from the top, a direct route to [direct], if any, taking
/// the full one.
({LineIntensity route, LineIntensity inactive}) routeIntensities(int? direct) =>
    switch (direct) {
      int() => (route: LineIntensity.partial, inactive: LineIntensity.dim),
      null => (route: LineIntensity.full, inactive: LineIntensity.partial),
    };

/// A chevron halfway along each leg of the route through [points], and
/// which way it points: the direction of the leg on a north-up Web
/// Mercator map, in radians clockwise from up.
List<({Place at, double heading})> legChevrons(List<Place> points) => [
  for (var i = 1; i < points.length; i++)
    (
      at: _midway(points[i - 1], points[i]),
      heading: _heading(points[i - 1], points[i]),
    ),
];

/// [p]'s height on the Web Mercator map, up positive, in radians.
double _mercatorY(Place p) => log(tan(pi / 4 + p.lat * pi / 360));

/// Halfway from [a] to [b] on the Web Mercator map.
Place _midway(Place a, Place b) => Place(
  lat: (2 * atan(exp((_mercatorY(a) + _mercatorY(b)) / 2)) - pi / 2) * 180 / pi,
  lon: (a.lon + b.lon) / 2,
);

/// The direction from [a] to [b] on a north-up Web Mercator map.
double _heading(Place a, Place b) =>
    atan2((b.lon - a.lon) * pi / 180, _mercatorY(b) - _mercatorY(a));
