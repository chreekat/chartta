import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:test/test.dart';

/// Pallas-Yllästunturi plus Olos; the expected indices come from the
/// slippy-map formula evaluated independently in Python.
const area = BoundingBox(south: 67.50, west: 23.55, north: 68.45, east: 24.65);

void main() {
  test('a point maps to its slippy-map tile', () {
    expect(
      TileId.containing(lat: 68.0, lon: 24.0, z: 10),
      const TileId(z: 10, x: 580, y: 245),
    );
    expect(
      TileId.containing(lat: 68.45, lon: 23.55, z: 12),
      const TileId(z: 12, x: 2315, y: 966),
    );
  });

  test('the whole world at zoom 0 is one tile', () {
    const world = BoundingBox(
      south: -85.0511,
      west: -180,
      north: 85.0511,
      east: 179.999,
    );
    expect(world.tilesAt(0).toList(), [const TileId(z: 0, x: 0, y: 0)]);
  });

  test('the test area at zoom 8 is 2 columns by 3 rows, north-west first', () {
    final tiles = area.tilesAt(8).toList();
    expect(tiles.length, 6);
    expect(tiles.first, const TileId(z: 8, x: 144, y: 60));
    expect(tiles.last, const TileId(z: 8, x: 145, y: 62));
  });

  test('tile counts per zoom for the test area', () {
    expect(
      {for (var z = 8; z <= 16; z++) z: area.tileCountAt(z)},
      {
        8: 6,
        9: 15,
        10: 40,
        11: 120,
        12: 420,
        13: 1534,
        14: 5967,
        15: 23432,
        16: 93063,
      },
    );
  });

  test('a zoom range enumerates coarse levels first', () {
    final tiles = area.tilesOver(const ZoomRange(min: 8, max: 9)).toList();
    expect(tiles.length, 21);
    expect(tiles.take(6).every((t) => t.z == 8), isTrue);
    expect(tiles.skip(6).every((t) => t.z == 9), isTrue);
  });
}
