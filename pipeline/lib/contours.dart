/// The ground a sheet's contours are traced from, and what is made of the
/// lines.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' show decodeWebP;
import 'package:pmtiles/pmtiles.dart' hide Tile;

import 'tiles.dart';

/// How far apart the contours are, in meters, from each zoom on. The app's
/// `contourSteps` are the same.
const contourSteps = {
  0: 1000,
  4: 500,
  6: 200,
  8: 100,
  10: 50,
  12: 20,
  13: 10,
  14: 5,
};

/// How far apart the contours are at [zoom].
int contourStepAt(int zoom) =>
    contourSteps.entries.lastWhere((step) => step.key <= zoom).value;

/// The deepest zoom of the contours of the sheets of the grid at [sheetZoom].
int deepestContoursIn(int sheetZoom) =>
    deepestIn(sheetZoom) ?? contourSteps.keys.last;

/// Heights in meters on a grid in Web Mercator, the north row first; NaN where
/// there are none. [west] and [north] are of its corner and [pixel] its pixels'
/// size, all in the projection's meters.
typedef Ground = ({
  int columns,
  int rows,
  Float32List meters,
  double west,
  double north,
  double pixel,
});

/// Half the width of the world in Web Mercator's meters.
const _edge = 20037508.342789244;

/// The heights [archive], of Terrarium tiles, has of [sheet] and of one tile
/// all around it, so that the lines of sheets side by side meet; null when it
/// has none. They are of the deepest zoom the sheet is drawn from, or the
/// archive's if that is less.
Future<Ground?> groundAround(PmTilesArchive archive, Tile sheet) async {
  final zoom = math.min(
    archive.header.maxZoom.toInt(),
    deepestContoursIn(sheet.zoom),
  );
  final across = 1 << (zoom - sheet.zoom);
  final column = sheet.column * across - 1;
  final row = sheet.row * across - 1;
  final tiles = <(int, int), ({int size, Float32List meters})>{};
  for (var y = 0; y < across + 2; y++) {
    for (var x = 0; x < across + 2; x++) {
      final n = 1 << zoom;
      if (column + x < 0 || column + x >= n || row + y < 0 || row + y >= n) {
        continue;
      }
      final ({int size, Float32List meters}) tile;
      try {
        tile = _heights(
          Uint8List.fromList(
            (await archive.tile(ZXY(zoom, column + x, row + y).toTileId()))
                .bytes(),
          ),
        );
      } on TileNotFoundException {
        continue;
      }
      tiles[(x, y)] = tile;
    }
  }
  if (tiles.isEmpty) return null;
  final size = tiles.values.first.size;
  final side = (across + 2) * size;
  final meters = Float32List(side * side)
    ..fillRange(0, side * side, double.nan);
  for (final MapEntry(key: (x, y), value: tile) in tiles.entries) {
    for (var line = 0; line < size; line++) {
      final to = (y * size + line) * side + x * size;
      meters.setRange(to, to + size, tile.meters, line * size);
    }
  }
  final tileMeters = 2 * _edge / (1 << zoom);
  return (
    columns: side,
    rows: side,
    meters: meters,
    west: column * tileMeters - _edge,
    north: _edge - row * tileMeters,
    pixel: tileMeters / size,
  );
}

/// The heights in the Terrarium tile [webp].
({int size, Float32List meters}) _heights(Uint8List webp) {
  final image = decodeWebP(webp);
  if (image == null || image.width != image.height) {
    throw const FormatException('not a square WebP tile');
  }
  final meters = Float32List(image.width * image.height);
  var i = 0;
  for (final pixel in image) {
    meters[i++] = pixel.r * 256 + pixel.g + pixel.b / 256 - 32768;
  }
  return (size: image.width, meters: meters);
}

/// [ground] with each height averaged with those around it, by a Gaussian of
/// 0.8 pixels: enough to take out the steps between tiles. Where there is no
/// height there still is none.
Ground smoothed(Ground ground) {
  const reach = 2;
  final weights = [
    for (var d = -reach; d <= reach; d++) math.exp(-d * d / (2 * 0.8 * 0.8)),
  ];
  final (:columns, :rows, :meters, west: _, north: _, pixel: _) = ground;

  Float32List along(Float32List from, {required int step, required bool east}) {
    final to = Float32List(from.length);
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final at = row * columns + column;
        if (from[at].isNaN) {
          to[at] = double.nan;
          continue;
        }
        final (here, end) = east ? (column, columns) : (row, rows);
        var sum = 0.0;
        var weight = 0.0;
        for (var d = -reach; d <= reach; d++) {
          if (here + d < 0 || here + d >= end) continue;
          final height = from[at + d * step];
          if (height.isNaN) continue;
          sum += height * weights[d + reach];
          weight += weights[d + reach];
        }
        to[at] = sum / weight;
      }
    }
    return to;
  }

  return (
    columns: columns,
    rows: rows,
    meters: along(
      along(meters, step: 1, east: true),
      step: columns,
      east: false,
    ),
    west: ground.west,
    north: ground.north,
    pixel: ground.pixel,
  );
}

/// A GDAL virtual raster of [ground], its heights in the file [heights] beside
/// it, little-endian.
String virtualRaster(Ground ground, {required String heights}) =>
    '''
<VRTDataset rasterXSize="${ground.columns}" rasterYSize="${ground.rows}">
  <SRS>EPSG:3857</SRS>
  <GeoTransform>${ground.west}, ${ground.pixel}, 0, ${ground.north}, 0, ${-ground.pixel}</GeoTransform>
  <VRTRasterBand dataType="Float32" band="1" subClass="VRTRawRasterBand">
    <NoDataValue>nan</NoDataValue>
    <SourceFilename relativeToVRT="1">$heights</SourceFilename>
    <ByteOrder>LSB</ByteOrder>
  </VRTRasterBand>
</VRTDataset>
''';

/// The GeoJSON [line] that gdal_contour wrote, as tippecanoe is to tile it: from
/// the first zoom of the grid at [sheetZoom] whose step it is on, with its
/// height as a whole number. Null for one at sea level or below: those are
/// mostly false lines out at sea.
String? tiledFrom(String line, {required int sheetZoom}) {
  final feature = jsonDecode(line) as Map<String, Object?>;
  final height = ((feature['properties']! as Map)['ele'] as num).round();
  if (height <= 0) return null;
  return jsonEncode({
    'type': 'Feature',
    'tippecanoe': {
      'minzoom': [
        for (var z = sheetZoom; z <= deepestContoursIn(sheetZoom); z++) z,
      ].firstWhere((zoom) => height % contourStepAt(zoom) == 0),
    },
    'properties': {'ele': height},
    'geometry': feature['geometry'],
  });
}
