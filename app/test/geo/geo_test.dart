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

  group('placeFromText', () {
    // N51 03.30 W002 24.82
    const n51w002 = Place(lat: 51 + 3.30 / 60, lon: -(2 + 24.82 / 60));

    void expectPlace(String text, Place want) {
      final got = placeFromText(text);
      expect(got, isNotNull, reason: text);
      expect(got!.lat, closeTo(want.lat, 1e-9), reason: text);
      expect(got.lon, closeTo(want.lon, 1e-9), reason: text);
    }

    test('reads back what latLonText writes, to the hundredth of a minute', () {
      for (final p in const [
        Place(lat: 68.1732, lon: 24.0922),
        Place(lat: -33.8688, lon: 151.2093),
        Place(lat: 51.055, lon: -2.4137),
        Place(lat: -0.001, lon: -179.999),
        Place(lat: 90, lon: 180),
        Place(lat: 0, lon: 0),
      ]) {
        final got = placeFromText(latLonText(p));
        expect(got, isNotNull, reason: latLonText(p));
        expect(got!.lat, closeTo(p.lat, 0.01 / 60), reason: latLonText(p));
        expect(got.lon, closeTo(p.lon, 0.01 / 60), reason: latLonText(p));
      }
    });

    test('ignores case, padding of minutes, and whitespace between parts', () {
      for (final text in const [
        'N51 3.30 W002 24.82',
        'N51 03.30 W002 24.82',
        'N5103.30W00224.82',
        'n51 3.30 w002 24.82',
        '  N 51 3.30   W 002 24.82  ',
      ]) {
        expectPlace(text, n51w002);
      }
    });

    test('takes the TSD keyboard form, four digits of minutes, MMhh', () {
      expectPlace('N510330W0022482', n51w002);
      expectPlace('N51 0330 W002 2482', n51w002);
      expectPlace(
        'N421445E0420288',
        const Place(lat: 42 + 14.45 / 60, lon: 42 + 2.88 / 60),
      );
    });

    test('reads each half on its own, so the forms may mix', () {
      expectPlace('N51 3.30 W0022482', n51w002);
      expectPlace('N510330 W002 24.82', n51w002);
    });

    test('takes minutes to any number of decimal places', () {
      expectPlace('N51 3.3 W002 24.820', n51w002);
    });

    test('rejects text that is not a whole, valid place', () {
      for (final text in const [
        '',
        '51 3.30 W002 24.82', // no latitude hemisphere
        'N51 3.30 002 24.82', // no longitude hemisphere
        'E002 24.82 N51 3.30', // longitude first
        'N51 3.30', // lone latitude
        'N91 0.00 E000 0.00', // latitude over 90
        'N90 0.01 E000 0.00',
        'N00 0.00 E181 0.00', // longitude over 180
        'N00 0.00 W180 0.01',
        'N51 60.00 W002 24.82', // minutes of 60
        'N51 6000 W002 2482',
        'N51 3.30 W002 24.82 X', // trailing junk
        'N51 3.30 W002 24.82 N51 3.30',
        'N5 3.30 W2 24.82', // unpadded degrees
        'N51 3 W002 24', // whole minutes without a point
        'N51 330 W002 2482', // three digits of minutes without a point
        'N51 3. W002 24.82', // point without decimals
        'N5 1 3.30 W002 24.82', // space inside a number
      ]) {
        expect(placeFromText(text), isNull, reason: text);
      }
    });
  });
}
