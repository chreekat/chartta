import 'dart:math' as math;

/// A Web Mercator tile in XYZ addressing (row 0 at the north).
class Tile {
  const Tile(this.zoom, this.column, this.row);

  final int zoom;
  final int column;
  final int row;

  /// The row in TMS addressing (row 0 at the south), as MBTiles stores it.
  int get tmsRow => (1 << zoom) - 1 - row;

  @override
  bool operator ==(Object other) =>
      other is Tile &&
      zoom == other.zoom &&
      column == other.column &&
      row == other.row;

  @override
  int get hashCode => Object.hash(zoom, column, row);

  @override
  String toString() => 'Tile($zoom, $column, $row)';
}

/// A geographic bounding box in WGS84 degrees.
class BBox {
  const BBox({
    required this.west,
    required this.south,
    required this.east,
    required this.north,
  });

  final double west;
  final double south;
  final double east;
  final double north;

  /// `west,south,east,north`, the MBTiles `bounds` metadata format.
  String toMetadata() => '$west,$south,$east,$north';
}

/// The tile containing a point, with the world's edges clamped to the last tile.
Tile tileAt({required double lat, required double lon, required int zoom}) {
  final n = 1 << zoom;
  final latRad = lat * math.pi / 180;
  final x = ((lon + 180) / 360 * n).floor();
  final y =
      ((1 - math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
              2 *
              n)
          .floor();
  return Tile(zoom, x.clamp(0, n - 1), y.clamp(0, n - 1));
}

/// Every tile at [zoom] that intersects [bbox], in row-major order.
Iterable<Tile> tilesCovering(BBox bbox, {required int zoom}) sync* {
  final nw = tileAt(lat: bbox.north, lon: bbox.west, zoom: zoom);
  final se = tileAt(lat: bbox.south, lon: bbox.east, zoom: zoom);
  for (var row = nw.row; row <= se.row; row++) {
    for (var column = nw.column; column <= se.column; column++) {
      yield Tile(zoom, column, row);
    }
  }
}

/// Parses `8-14` or `12` into the inclusive list of zoom levels.
List<int> parseZoomRange(String text) {
  final parts = text.split('-');
  if (parts.length > 2) throw FormatException('not a zoom range', text);
  final from = int.parse(parts.first);
  final to = int.parse(parts.last);
  if (from > to) throw FormatException('zoom range is reversed', text);
  return [for (var z = from; z <= to; z++) z];
}
