import 'dart:math';

/// One slippy-map tile address in the Web Mercator tile matrix.
class TileId {
  const TileId({required this.z, required this.x, required this.y});

  final int z;
  final int x;
  final int y;

  /// The tile at zoom [z] whose area contains the WGS84 point.
  factory TileId.containing({
    required double lat,
    required double lon,
    required int z,
  }) {
    final n = 1 << z;
    final latRad = lat * pi / 180;
    final x = ((lon + 180) / 360 * n).floor();
    final y = ((1 - log(tan(latRad) + 1 / cos(latRad)) / pi) / 2 * n).floor();
    return TileId(z: z, x: x.clamp(0, n - 1), y: y.clamp(0, n - 1));
  }

  @override
  bool operator ==(Object other) =>
      other is TileId && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);

  @override
  String toString() => 'TileId($z/$x/$y)';
}

/// An inclusive range of zoom levels.
class ZoomRange {
  const ZoomRange({required this.min, required this.max}) : assert(min <= max);

  final int min;
  final int max;

  Iterable<int> get levels => Iterable.generate(max - min + 1, (i) => min + i);
}

/// A WGS84 bounding box, degrees.
class BoundingBox {
  const BoundingBox({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  @override
  String toString() => 'BoundingBox(S $south, W $west, N $north, E $east)';

  /// Every tile at zoom [z] that intersects the box, north-west first,
  /// row by row.
  Iterable<TileId> tilesAt(int z) sync* {
    final nw = TileId.containing(lat: north, lon: west, z: z);
    final se = TileId.containing(lat: south, lon: east, z: z);
    for (var y = nw.y; y <= se.y; y++) {
      for (var x = nw.x; x <= se.x; x++) {
        yield TileId(z: z, x: x, y: y);
      }
    }
  }

  int tileCountAt(int z) {
    final nw = TileId.containing(lat: north, lon: west, z: z);
    final se = TileId.containing(lat: south, lon: east, z: z);
    return (se.x - nw.x + 1) * (se.y - nw.y + 1);
  }

  /// [tilesAt] for each level of [zooms], coarsest level first.
  Iterable<TileId> tilesOver(ZoomRange zooms) => zooms.levels.expand(tilesAt);

  int tileCountOver(ZoomRange zooms) =>
      zooms.levels.fold(0, (sum, z) => sum + tileCountAt(z));
}
