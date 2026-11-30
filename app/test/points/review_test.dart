import 'package:chartta/points/review.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

void main() {
  group('the review window', () {
    final waypoint = Waypoint(
      index: 1,
      position: const LatLon(lon: 24.0921, lat: 68.17315),
      freeText: 'LUNCH',
    );

    test('shows index, free text, coordinates, bearing and distance, in '
        'their columns, blank where data is not kept', () {
      expect(
        reviewLines(waypoint, here: const LatLon(lon: 24.0921, lat: 68.0921)),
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
          here: const LatLon(lon: 24.0, lat: 68.0),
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
        position: const LatLon(lon: -3.5, lat: -0.25),
      );
      expect(
        reviewLines(south, here: null)[2].trimRight(),
        'S00 15.00 W003 30.00',
      );
      expect(reviewLines(south, here: null)[0].trimRight(), 'W12');
    });
  });
}
