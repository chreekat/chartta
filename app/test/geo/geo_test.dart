import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

void main() {
  test('distance is great-circle, in kilometers', () {
    const pallas = LatLon(lon: 24.1, lat: 68.0);
    const north = LatLon(lon: 24.1, lat: 69.0);
    expect(distanceKm(pallas, north), closeTo(111.2, 0.1));
    expect(distanceKm(pallas, pallas), 0);
  });

  test('bearing is the initial great-circle bearing, in true degrees', () {
    const origin = LatLon(lon: 0, lat: 0);
    expect(bearingDegrees(origin, const LatLon(lon: 0, lat: 1)), 0);
    expect(
      bearingDegrees(origin, const LatLon(lon: 1, lat: 0)),
      closeTo(90, 1e-9),
    );
    expect(
      bearingDegrees(origin, const LatLon(lon: -1, lat: 0)),
      closeTo(270, 1e-9),
    );
    expect(
      bearingDegrees(origin, const LatLon(lon: 0, lat: -1)),
      closeTo(180, 1e-9),
    );
  });
}
