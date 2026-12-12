/// Fitting marks on the map into a window, as MapLibre's zoom levels and
/// Web Mercator projection lay them out. Pure Dart.
library;

import 'dart:math';

import '../geo/geo.dart';

/// A mark drawn at a place: how far it reaches from the place, in logical
/// pixels, on each side.
typedef Mark = ({Place at, double left, double right, double up, double down});

/// The world's width at MapLibre's zoom 0, in logical pixels, doubling
/// with each level.
const _tile = 512.0;

/// The center and zoom, north up, that show [marks] whole in a window
/// [width] by [height] logical pixels, as large as they fit, at [maxZoom]
/// at most: the marks' extent centered in the window.
({Place center, double zoom}) fitMarks(
  List<Mark> marks, {
  required double width,
  required double height,
  double maxZoom = 16,
}) {
  // Each place on the unit Web Mercator square.
  final unit = [
    for (final mark in marks)
      (x: (mark.at.lon + 180) / 360, y: _mercatorY(mark.at.lat)),
  ];
  ({double left, double top, double right, double bottom}) extent(
    double world,
  ) => (
    left: [for (final (i, m) in marks.indexed) unit[i].x * world - m.left]
        .reduce(min),
    top: [for (final (i, m) in marks.indexed) unit[i].y * world - m.up]
        .reduce(min),
    right: [for (final (i, m) in marks.indexed) unit[i].x * world + m.right]
        .reduce(max),
    bottom: [for (final (i, m) in marks.indexed) unit[i].y * world + m.down]
        .reduce(max),
  );
  double worldAt(double zoom) => _tile * pow(2, zoom);
  bool fits(double zoom) {
    final e = extent(worldAt(zoom));
    return e.right - e.left <= width && e.bottom - e.top <= height;
  }

  var zoom = maxZoom;
  if (!fits(zoom)) {
    var (lo, hi) = (0.0, maxZoom);
    for (var i = 0; i < 30; i++) {
      final mid = (lo + hi) / 2;
      (lo, hi) = fits(mid) ? (mid, hi) : (lo, mid);
    }
    zoom = lo;
  }
  final world = worldAt(zoom);
  final e = extent(world);
  return (
    center: Place(
      lat: _latitude((e.top + e.bottom) / 2 / world),
      lon: (e.left + e.right) / 2 / world * 360 - 180,
    ),
    zoom: zoom,
  );
}

/// [lat]'s height on the unit Web Mercator square, 0 at the top.
double _mercatorY(double lat) {
  final phi = lat * pi / 180;
  return (1 - log(tan(phi) + 1 / cos(phi)) / pi) / 2;
}

/// The latitude at height [y] on the unit Web Mercator square.
double _latitude(double y) {
  final n = pi * (1 - 2 * y);
  return atan((exp(n) - exp(-n)) / 2) * 180 / pi;
}
