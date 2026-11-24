import 'package:mml_crawl/tiles.dart';
import 'package:test/test.dart';

void main() {
  group('tileAt', () {
    test('the north-west corner of the world is tile 0/0 at every zoom', () {
      expect(tileAt(lat: 85.0511, lon: -180, zoom: 0), const Tile(0, 0, 0));
      expect(tileAt(lat: 85.0511, lon: -180, zoom: 5), const Tile(5, 0, 0));
    });

    test('Pallas (68.0 N, 24.1 E) is z14 column 9288 row 3920 (checked against MML)', () {
      expect(
        tileAt(lat: 68.0, lon: 24.1, zoom: 14),
        const Tile(14, 9288, 3920),
      );
    });

    test('the east and south edges clamp to the last tile', () {
      expect(tileAt(lat: -85.0511, lon: 180, zoom: 3), const Tile(3, 7, 7));
    });
  });

  group('tilesCovering', () {
    const area = BBox(west: 23.55, south: 67.50, east: 24.65, north: 68.45);

    test('a bbox smaller than one tile yields that tile', () {
      const small = BBox(west: 24.10, south: 68.00, east: 24.11, north: 68.01);
      expect(tilesCovering(small, zoom: 8).toList(), [const Tile(8, 145, 61)]);
    });

    test('the test area at z8 is a 2 by 3 block', () {
      final tiles = tilesCovering(area, zoom: 8).toList();
      expect(tiles, hasLength(6));
      expect(tiles.first, const Tile(8, 144, 60));
      expect(tiles.last, const Tile(8, 145, 62));
    });

    test('tile counts per zoom match the independent computation', () {
      expect(
        {for (var z = 8; z <= 14; z++) z: tilesCovering(area, zoom: z).length},
        {8: 6, 9: 15, 10: 40, 11: 120, 12: 420, 13: 1534, 14: 5967},
      );
    });
  });

  group('Tile.tmsRow', () {
    test('flips the XYZ row within the zoom level', () {
      expect(const Tile(0, 0, 0).tmsRow, 0);
      expect(const Tile(1, 0, 0).tmsRow, 1);
      expect(const Tile(1, 0, 1).tmsRow, 0);
      expect(const Tile(14, 9288, 3920).tmsRow, 16383 - 3920);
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
