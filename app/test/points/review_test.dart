import 'package:chartta/points/review.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

void main() {
  final date = DateTime.utc(2026);

  group('the review window', () {
    final waypoint = Waypoint(
      index: 1,
      position: const Place(lon: 24.0921, lat: 68.17315),
      label: 'LUNCH',
      type: PointType.rest,
    );

    test('shows index, type code, label, planned ETE and ETA, coordinates, '
        'magnetic bearing and distance, in their columns, blank where data '
        'is not kept', () {
      expect(
        reviewLines(
          waypoint,
          here: const Place(lon: 24.0921, lat: 68.0921),
          date: date,
        ),
        [
          'W01 BR LUNCH    ETE 02:15 ETA 02:15',
          '                     347°M   9.0 KM',
          'N68 10.39 E024 5.53                ',
        ],
      );
    });

    test('writes the bearing in three digits', () {
      expect(
        reviewLines(
          waypoint,
          here: const Place(lon: 24.0, lat: 68.0),
          date: date,
        )[1].substring(21, 26),
        '358°M',
      );
    });

    test('shows a known elevation in whole meters at the end of the '
        'coordinates\' line', () {
      expect(
        reviewLines(waypoint, here: null, date: date, elevation: 809.6)[2],
        'N68 10.39 E024 5.53           810 M',
      );
    });

    test('leaves bearing, distance, ETE and ETA blank without a position', () {
      final lines = reviewLines(waypoint, here: null, date: date);
      expect(lines[0].trimRight(), 'W01 BR LUNCH');
      expect(lines[1].trim(), isEmpty);
    });

    test('on the ROUTE sub-page, shows only the first line and the '
        'distance, ending where the full window\'s does', () {
      expect(
        routeReviewLines(
          waypoint,
          here: const Place(lon: 24.0921, lat: 68.0921),
          date: date,
        ),
        [
          'W01 BR LUNCH    ETE 02:15 ETA 02:15',
          '                             9.0 KM',
          '                                   ',
        ],
      );
    });

    test('on the ROUTE sub-page, measures distance and ETE through the '
        'places on the way', () {
      final lines = routeReviewLines(
        waypoint,
        here: const Place(lon: 24.0921, lat: 68.0921),
        date: date,
        via: const [Place(lon: 24.0921, lat: 68.0)],
      );
      expect(lines[0], endsWith('ETE 07:22 ETA 07:22'));
      expect(lines[1], endsWith(' 29.5 KM'));
    });

    test('before a point is placed, shows only its index, its data to '
        'come', () {
      expect(nextPointLines('W13'), [
        'W13 ...                            ',
        '                                   ',
        '                                   ',
      ]);
    });

    test('marks the southern and western hemispheres', () {
      final south = Waypoint(
        index: 12,
        position: const Place(lon: -3.5, lat: -0.25),
      );
      expect(
        reviewLines(south, here: null, date: date)[2].trimRight(),
        'S00 15.00 W003 30.00',
      );
      expect(
        reviewLines(south, here: null, date: date)[0].trimRight(),
        'W12 WP',
      );
    });
  });
}
