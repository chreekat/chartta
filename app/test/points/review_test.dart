import 'dart:ui';

import 'package:chartta/points/review.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:maplibre/maplibre.dart' show Geographic;
import 'package:test/test.dart';

void main() {
  group('the waypoint at a tap', () {
    test('is the one whose symbol or label it touches, nearest first', () {
      final marks = [(1, const Offset(100, 100)), (2, const Offset(130, 100))];
      expect(waypointAt(marks, const Offset(104, 96)), 1);
      expect(waypointAt(marks, const Offset(127, 100)), 2);
      expect(waypointAt(marks, const Offset(100 + 60, 100)), 2);
    });

    test('is none when the tap is clear of every mark', () {
      final marks = [(1, const Offset(100, 100))];
      expect(waypointAt(marks, const Offset(100, 160)), isNull);
      expect(waypointAt(marks, const Offset(40, 100)), isNull);
      expect(waypointAt(marks, const Offset(300, 100)), isNull);
    });
  });

  test('distance is great-circle, in kilometers', () {
    const pallas = Geographic(lon: 24.1, lat: 68.0);
    const north = Geographic(lon: 24.1, lat: 69.0);
    expect(distanceKm(pallas, north), closeTo(111.2, 0.1));
    expect(distanceKm(pallas, pallas), 0);
  });

  test('bearing is the initial great-circle bearing, in true degrees', () {
    const origin = Geographic(lon: 0, lat: 0);
    expect(bearingDegrees(origin, const Geographic(lon: 0, lat: 1)), 0);
    expect(
      bearingDegrees(origin, const Geographic(lon: 1, lat: 0)),
      closeTo(90, 1e-9),
    );
    expect(
      bearingDegrees(origin, const Geographic(lon: -1, lat: 0)),
      closeTo(270, 1e-9),
    );
    expect(
      bearingDegrees(origin, const Geographic(lon: 0, lat: -1)),
      closeTo(180, 1e-9),
    );
  });

  group('the review window', () {
    final waypoint = Waypoint(
      index: 1,
      position: const Geographic(lon: 24.0921, lat: 68.17315),
      freeText: 'LUNCH',
    );

    test('shows index, free text, coordinates, bearing and distance, in '
        'their columns, blank where data is not kept', () {
      expect(
        reviewLines(
          waypoint,
          here: const Geographic(lon: 24.0921, lat: 68.0921),
        ),
        [
          'W01    LUNCH                          ',
          '                        000°    9.0 KM',
          'N68 10.39 E024 5.53                   ',
        ],
      );
    });

    test('pads the bearing to three digits', () {
      expect(
        reviewLines(
          waypoint,
          here: const Geographic(lon: 24.0, lat: 68.0),
        )[1].substring(24, 28),
        '011°',
      );
    });

    test('leaves bearing and distance blank without a position', () {
      expect(reviewLines(waypoint, here: null)[1].trim(), isEmpty);
    });

    test('marks the southern and western hemispheres', () {
      final south = Waypoint(
        index: 12,
        position: const Geographic(lon: -3.5, lat: -0.25),
      );
      expect(
        reviewLines(south, here: null)[2].trimRight(),
        'S00 15.00 W003 30.00',
      );
      expect(reviewLines(south, here: null)[0].trimRight(), 'W12');
    });
  });
}
