import 'dart:math' as math;

/// A Web Mercator tile in XYZ addressing (row 0 at the north).
typedef Tile = ({int zoom, int column, int row});

/// The row of [tile] in TMS addressing (row 0 at the south), as MBTiles
/// stores it.
int tmsRow(Tile tile) => (1 << tile.zoom) - 1 - tile.row;

/// A geographic bounding box in WGS84 degrees.
typedef BBox = ({double west, double south, double east, double north});

/// The test area as `west,south,east,north`: Pallas-Yllästunturi national
/// park plus Olos.
const testAreaBBox = '23.55,67.50,24.65,68.45';

/// [bbox] as `west,south,east,north`, the MBTiles `bounds` metadata format.
String boundsMetadata(BBox bbox) =>
    '${bbox.west},${bbox.south},${bbox.east},${bbox.north}';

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
  return (zoom: zoom, column: x.clamp(0, n - 1), row: y.clamp(0, n - 1));
}

/// Every tile at [zoom] that intersects [bbox], in row-major order.
Iterable<Tile> tilesCovering(BBox bbox, {required int zoom}) sync* {
  final nw = tileAt(lat: bbox.north, lon: bbox.west, zoom: zoom);
  final se = tileAt(lat: bbox.south, lon: bbox.east, zoom: zoom);
  for (var row = nw.row; row <= se.row; row++) {
    for (var column = nw.column; column <= se.column; column++) {
      yield (zoom: zoom, column: column, row: row);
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
