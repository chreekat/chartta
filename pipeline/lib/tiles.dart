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

/// The zooms of the grids an area's sheets are cut on: a sheet is one tile of
/// a grid, and the tiles below it down to the next grid. The app's
/// `sheetZooms` are these, after the zoom of the one sheet that is the
/// overview of the world, 0.
const sheetZooms = [6, 9];

/// The zooms of every grid of sheets, the overview's among them.
const gridZooms = [0, ...sheetZooms];

/// The deepest zoom of the sheets of the grid at [sheetZoom]; null for as
/// deep as there are tiles.
int? deepestIn(int sheetZoom) => switch (gridZooms.indexOf(sheetZoom) + 1) {
  final next when next < gridZooms.length => gridZooms[next] - 1,
  _ => null,
};

/// The zoom of the grid whose sheets hold the tiles of [zoom]; the first for
/// a tile no sheet holds.
int sheetZoomOf(int zoom) => sheetZooms.lastWhere(
  (sheetZoom) => sheetZoom <= zoom,
  orElse: () => sheetZooms.first,
);

/// The ground [tile] covers.
BBox boundsOf(Tile tile) {
  final n = 1 << tile.zoom;
  double lon(int column) => column / n * 360 - 180;
  double lat(int row) {
    final y = math.pi * (1 - 2 * row / n);
    return math.atan((math.exp(y) - math.exp(-y)) / 2) * 180 / math.pi;
  }

  return (
    west: lon(tile.column),
    south: lat(tile.row + 1),
    east: lon(tile.column + 1),
    north: lat(tile.row),
  );
}

/// [bbox] drawn in by a hair, so that a tile it only touches is not in it.
BBox inset(BBox bbox) => (
  west: bbox.west + 1e-6,
  south: bbox.south + 1e-6,
  east: bbox.east - 1e-6,
  north: bbox.north - 1e-6,
);

/// The ground of every sheet of the grid at [sheetZoom] that intersects
/// [bbox].
BBox wholeSheets(BBox bbox, {required int sheetZoom}) {
  final sheets = tilesCovering(bbox, zoom: sheetZoom).toList();
  final first = boundsOf(sheets.first);
  final last = boundsOf(sheets.last);
  return inset((
    west: first.west,
    south: last.south,
    east: last.east,
    north: first.north,
  ));
}

/// Parses `west,south,east,north`, the inverse of [boundsMetadata].
BBox parseBBox(String text) => switch (text.split(',')) {
  [final west, final south, final east, final north] => (
    west: double.parse(west),
    south: double.parse(south),
    east: double.parse(east),
    north: double.parse(north),
  ),
  _ => throw FormatException('not west,south,east,north', text),
};
