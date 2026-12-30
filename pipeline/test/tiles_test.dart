import 'package:pipeline/tiles.dart';
import 'package:test/test.dart';

void main() {
  group('tileAt', () {
    test('the north-west corner of the world is tile 0/0 at every zoom', () {
      expect(tileAt(lat: 85.0511, lon: -180, zoom: 0), (
        zoom: 0,
        column: 0,
        row: 0,
      ));
      expect(tileAt(lat: 85.0511, lon: -180, zoom: 5), (
        zoom: 5,
        column: 0,
        row: 0,
      ));
    });

    test('Pallas (68.0 N, 24.1 E) is z14 column 9288 row 3920 (checked against MML)', () {
      expect(tileAt(lat: 68.0, lon: 24.1, zoom: 14), (
        zoom: 14,
        column: 9288,
        row: 3920,
      ));
    });

    test('the east and south edges clamp to the last tile', () {
      expect(tileAt(lat: -85.0511, lon: 180, zoom: 3), (
        zoom: 3,
        column: 7,
        row: 7,
      ));
    });
  });

  group('tilesCovering', () {
    const BBox area = (west: 23.55, south: 67.50, east: 24.65, north: 68.45);

    test('a bbox smaller than one tile yields that tile', () {
      const BBox small = (west: 24.10, south: 68.00, east: 24.11, north: 68.01);
      expect(tilesCovering(small, zoom: 8).toList(), [
        (zoom: 8, column: 145, row: 61),
      ]);
    });

    test('the test area at z8 is a 2 by 3 block', () {
      final tiles = tilesCovering(area, zoom: 8).toList();
      expect(tiles, hasLength(6));
      expect(tiles.first, (zoom: 8, column: 144, row: 60));
      expect(tiles.last, (zoom: 8, column: 145, row: 62));
    });

    test('tile counts per zoom match the independent computation', () {
      expect(
        {for (var z = 8; z <= 14; z++) z: tilesCovering(area, zoom: z).length},
        {8: 6, 9: 15, 10: 40, 11: 120, 12: 420, 13: 1534, 14: 5967},
      );
    });
  });

  test('a tile\'s bounds, drawn in, cover that tile alone', () {
    const tile = (zoom: 9, column: 290, row: 120);
    for (var z = 9; z <= 11; z++) {
      final tiles = tilesCovering(inset(boundsOf(tile)), zoom: z);
      expect(tiles, hasLength(1 << 2 * (z - 9)));
      expect(
        {for (final t in tiles) (t.column >> z - 9, t.row >> z - 9)},
        {(290, 120)},
      );
    }
  });

  test('an area widened to whole sheets touches the same sheets, and has '
      'every tile of each', () {
    final area = parseBBox(testAreaBBox);
    final whole = wholeSheets(area, sheetZoom: 9);
    final sheets = tilesCovering(area, zoom: 9).toList();
    expect(tilesCovering(whole, zoom: 9), sheets);
    expect(tilesCovering(whole, zoom: 13), hasLength(sheets.length * 256));
  });

  test('a sheet goes as deep as the next grid, the last to the end', () {
    expect(
      {for (final zoom in sheetZooms) zoom: deepestIn(zoom)},
      {6: 8, 9: null},
    );
    expect(
      [for (var z = 4; z <= 13; z++) sheetZoomOf(z)],
      [
        ...[6, 6, 6, 6, 6],
        ...[9, 9, 9, 9, 9],
      ],
    );
  });

  group('tmsRow', () {
    test('flips the XYZ row within the zoom level', () {
      expect(tmsRow((zoom: 0, column: 0, row: 0)), 0);
      expect(tmsRow((zoom: 1, column: 0, row: 0)), 1);
      expect(tmsRow((zoom: 1, column: 0, row: 1)), 0);
      expect(tmsRow((zoom: 14, column: 9288, row: 3920)), 16383 - 3920);
    });
  });

  group('parseZoomRange', () {
    test('"8-14" is the inclusive list', () {
      expect(parseZoomRange('8-14'), [8, 9, 10, 11, 12, 13, 14]);
    });
    test('"12" is a single zoom', () {
      expect(parseZoomRange('12'), [12]);
    });
    test('a reversed range is an error', () {
      expect(() => parseZoomRange('14-8'), throwsFormatException);
    });
  });
}
