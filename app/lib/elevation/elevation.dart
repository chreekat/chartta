/// The height of the ground at places, read from an archive of Terrarium
/// elevation tiles in Web Mercator, as the pipeline cuts it. No Flutter.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' show decodeWebP;
import 'package:pmtiles/pmtiles.dart';

import '../geo/geo.dart';

/// The height in meters that a Terrarium pixel of [red], [green] and
/// [blue] encodes.
double terrariumMeters(int red, int green, int blue) =>
    red * 256 + green + blue / 256 - 32768;

/// A place among the Web Mercator tiles of one zoom: its tile, and where
/// in it the place is, [x] east and [y] south, each from 0 up to 1.
typedef TilePoint = ({int column, int row, double x, double y});

/// Where [place] is among the tiles of [zoom].
TilePoint tilePoint(Place place, int zoom) {
  final n = 1 << zoom;
  final lat = place.lat * pi / 180;
  final x = (place.lon + 180) / 360 * n;
  final y = (1 - log(tan(lat) + 1 / cos(lat)) / pi) / 2 * n;
  return (
    column: x.floor(),
    row: y.floor(),
    x: x - x.floor(),
    y: y - y.floor(),
  );
}

/// A tile's heights in meters: [size] rows of [size], the north row
/// first, each height that of the middle of its pixel.
typedef Heights = ({int size, Float32List meters});

/// The height at [x] east and [y] south in [tile], each from 0 to 1,
/// interpolated between the four pixels around it; past the outermost
/// pixels' middles, the edge's own heights.
double heightAt(Heights tile, double x, double y) {
  final (:size, :meters) = tile;
  final u = x * size - 0.5;
  final v = y * size - 0.5;
  final column = u.floor();
  final row = v.floor();
  double at(int row, int column) =>
      meters[row.clamp(0, size - 1) * size + column.clamp(0, size - 1)];
  double between(double a, double b, double t) => a + (b - a) * t;
  return between(
    between(at(row, column), at(row, column + 1), u - column),
    between(at(row + 1, column), at(row + 1, column + 1), u - column),
    v - row,
  );
}

/// The heights a Terrarium tile's [webp] holds; null when it does not
/// decode to a square image.
Heights? heightsFrom(Uint8List webp) {
  final image = decodeWebP(webp);
  if (image == null || image.width != image.height) return null;
  final size = image.width;
  final meters = Float32List(size * size);
  for (final pixel in image) {
    meters[pixel.y * size + pixel.x] = terrariumMeters(
      pixel.r.toInt(),
      pixel.g.toInt(),
      pixel.b.toInt(),
    );
  }
  return (size: size, meters: meters);
}

/// The elevation in meters of each of [places] that the archive at
/// [path] has a tile for at its deepest zoom; none when there is no such
/// file. Read on a thread of its own.
Future<Map<Place, double>> elevationsAt(String path, Set<Place> places) =>
    Isolate.run(() => _elevationsAt(path, places));

/// Decodes each tile once.
Future<Map<Place, double>> _elevationsAt(String path, Set<Place> places) async {
  if (!File(path).existsSync()) return const {};
  final archive = await PmTilesArchive.from(path);
  try {
    final zoom = archive.header.maxZoom;
    final byTile = <int, List<(Place, TilePoint)>>{};
    for (final place in places) {
      final point = tilePoint(place, zoom);
      final id = ZXY(zoom, point.column, point.row).toTileId();
      (byTile[id] ??= []).add((place, point));
    }
    final elevations = <Place, double>{};
    for (final MapEntry(key: id, value: inTile) in byTile.entries) {
      final Heights? heights;
      try {
        final tile = await archive.tile(id);
        heights = heightsFrom(Uint8List.fromList(tile.bytes()));
      } on TileNotFoundException {
        continue;
      }
      if (heights == null) continue;
      for (final (place, point) in inTile) {
        elevations[place] = heightAt(heights, point.x, point.y);
      }
    }
    return elevations;
  } finally {
    await archive.close();
  }
}
