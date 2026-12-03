import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

void main() {
  test('distance is great-circle, in kilometers', () {
    const pallas = Place(lon: 24.1, lat: 68.0);
    const north = Place(lon: 24.1, lat: 69.0);
    expect(distanceKm(pallas, north), closeTo(111.2, 0.1));
    expect(distanceKm(pallas, pallas), 0);
  });

  test('bearing is the initial great-circle bearing, in true degrees', () {
    const origin = Place(lon: 0, lat: 0);
    expect(bearingDegrees(origin, const Place(lon: 0, lat: 1)), 0);
    expect(
      bearingDegrees(origin, const Place(lon: 1, lat: 0)),
      closeTo(90, 1e-9),
    );
    expect(
      bearingDegrees(origin, const Place(lon: -1, lat: 0)),
      closeTo(270, 1e-9),
    );
    expect(
      bearingDegrees(origin, const Place(lon: 0, lat: -1)),
      closeTo(180, 1e-9),
    );
  });

  test('a circle around a place keeps its radius all round, and closes', () {
    const center = Place(lat: 68.0, lon: 24.1);
    final ring = circleAround(center, 0.05);
    for (final p in ring) {
      expect(distanceKm(center, p), closeTo(0.05, 0.0005));
    }
    expect(ring.first, ring.last);
  });
}
