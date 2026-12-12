import 'dart:math';

import 'package:chartta/geo/geo.dart';
import 'package:chartta/map/route_marks.dart';
import 'package:test/test.dart';

void main() {
  test('the route is drawn at full intensity, or partial while a direct '
      'route takes the full', () {
    expect(routeIntensity(null), LineIntensity.full);
    expect(routeIntensity(3), LineIntensity.partial);
  });

  test('each leg has a chevron halfway along it, pointing from its start '
      'to its end', () {
    const a = Place(lat: 68, lon: 24);
    const north = Place(lat: 68.1, lon: 24);
    const east = Place(lat: 68.1, lon: 24.3);
    final chevrons = legChevrons([a, north, east, north]);
    expect(chevrons, hasLength(3));
    expect(chevrons[0].heading, closeTo(0, 1e-9));
    expect(chevrons[1].heading, closeTo(pi / 2, 1e-9));
    expect(chevrons[2].heading, closeTo(-pi / 2, 1e-9));
    expect(chevrons[1].at.lon, closeTo(24.15, 1e-9));
    expect(chevrons[1].at.lat, closeTo(68.1, 1e-9));
    // Halfway on the map, a little north of halfway in latitude.
    expect(chevrons[0].at.lat, greaterThan(68.05));
    expect(chevrons[0].at.lat, lessThan(68.051));
    expect(legChevrons([a]), isEmpty);
  });
}
