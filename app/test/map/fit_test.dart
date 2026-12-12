import 'dart:math';

import 'package:chartta/geo/geo.dart';
import 'package:chartta/map/fit.dart';
import 'package:test/test.dart';

void main() {
  /// Where [place] lands in a window [width] by [height] centered on
  /// [center] at [zoom], in logical pixels from its top left.
  ({double x, double y}) inWindow(
    Place place, {
    required Place center,
    required double zoom,
    required double width,
    required double height,
  }) {
    final world = 512 * pow(2, zoom);
    double x(Place p) => (p.lon + 180) / 360 * world;
    double y(Place p) {
      final phi = p.lat * pi / 180;
      return (1 - log(tan(phi) + 1 / cos(phi)) / pi) / 2 * world;
    }

    return (
      x: x(place) - x(center) + width / 2,
      y: y(place) - y(center) + height / 2,
    );
  }

  Mark mark(Place at, {double right = 0}) =>
      (at: at, left: 5, right: right, up: 9, down: 9);

  test('the marks fill the window as far as they fit, their reach whole '
      'inside it, centered', () {
    const west = Place(lat: 68, lon: 24);
    const east = Place(lat: 68.02, lon: 24.1);
    final marks = [mark(west), mark(east, right: 60)];
    const width = 400.0, height = 300.0;
    final fit = fitMarks(marks, width: width, height: height);
    final w = inWindow(
      west,
      center: fit.center,
      zoom: fit.zoom,
      width: width,
      height: height,
    );
    final e = inWindow(
      east,
      center: fit.center,
      zoom: fit.zoom,
      width: width,
      height: height,
    );
    // Wider than tall, so the width binds: the west mark's left edge and
    // the east label's right end at the window's sides.
    expect(w.x - 5, closeTo(0, 0.01));
    expect(e.x + 60, closeTo(width, 0.01));
    expect(e.y - 9, greaterThanOrEqualTo(0));
    expect(w.y + 9, lessThanOrEqualTo(height));
    expect((e.y - 9 + w.y + 9) / 2, closeTo(height / 2, 0.01));
  });

  test('a lone mark or close ones stop at the most zoom', () {
    const here = Place(lat: 68, lon: 24);
    final fit = fitMarks([mark(here)], width: 400, height: 300, maxZoom: 16);
    expect(fit.zoom, 16);
    expect(fit.center.lat, closeTo(here.lat, 1e-6));
  });
}
