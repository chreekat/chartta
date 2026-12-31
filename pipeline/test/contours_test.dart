import 'dart:convert';
import 'dart:typed_data';

import 'package:pipeline/contours.dart';
import 'package:test/test.dart';

const _nan = double.nan;

Ground _ground(int columns, List<double> meters) => (
  columns: columns,
  rows: meters.length ~/ columns,
  meters: Float32List.fromList(meters),
  west: 0,
  north: 0,
  pixel: 1,
);

void main() {
  test('smoothing keeps an even slope, away from its edges, and has no height '
      'where there was none', () {
    final slope = [
      for (var row = 0; row < 7; row++)
        for (var column = 0; column < 7; column++) row * 10.0 + column,
    ];
    final smooth = smoothed(_ground(7, slope)).meters;
    expect(smooth[3 * 7 + 3], closeTo(33, 1e-4));
    final holed = smoothed(_ground(3, [5, _nan, 5, 5, 5, 5, 5, 5, 5])).meters;
    expect(holed[1], isNaN);
    expect([...holed]..removeAt(1), everyElement(closeTo(5, 1e-5)));
  });

  test('smoothing lowers a step between tiles', () {
    final smooth = smoothed(_ground(6, [0, 0, 0, 5, 5, 5])).meters;
    expect(smooth[3] - smooth[2], lessThan(3));
  });

  group('a traced line', () {
    String traced(num height) => jsonEncode({
      'type': 'Feature',
      'properties': {'ID': 0, 'ele': height},
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [0, 0],
          [1, 1],
        ],
      },
    });

    test('is tiled from the first zoom of its grid whose step it is on', () {
      int from(num height, {int sheetZoom = 9}) =>
          ((jsonDecode(tiledFrom(traced(height), sheetZoom: sheetZoom)!)
                      as Map)['tippecanoe']
                  as Map)['minzoom']
              as int;
      expect([500, 550, 520, 510, 505].map(from), [9, 10, 12, 13, 14]);
      expect(from(1000, sheetZoom: 0), 0);
      expect(from(500, sheetZoom: 0), 4);
      expect(from(1000, sheetZoom: 6), 6);
    });

    test('keeps its height, and none at sea level or below is kept', () {
      expect(
        (jsonDecode(tiledFrom(traced(505.0), sheetZoom: 9)!)
            as Map)['properties'],
        {'ele': 505},
      );
      expect(tiledFrom(traced(0), sheetZoom: 9), isNull);
      expect(tiledFrom(traced(-5), sheetZoom: 9), isNull);
    });
  });
}
