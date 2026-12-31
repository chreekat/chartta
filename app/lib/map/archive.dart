/// What a map archive holds. No Flutter.
library;

import 'dart:io';

import 'package:pmtiles/pmtiles.dart';

import '../advisories/advisories.dart';

/// What a map archive's tiles are, and so which style draws it.
enum MapKind { raster, vector }

/// The tiles of a map archive: their kind, and the zooms they are of.
typedef MapTiles = ({MapKind kind, int minZoom, int maxZoom});

/// The credit due for a map of [kind], by whose style draws it.
Advisory creditFor(MapKind kind) => switch (kind) {
  MapKind.raster => Advisory.landSurveyCredit,
  MapKind.vector => Advisory.openStreetMapCredit,
};

/// The deepest zoom of the contour archive at [path]; null when there is no
/// such file, or it is not of vector tiles.
Future<int?> contoursDepth(String path) async =>
    switch (await mapTilesIn(path)) {
      (kind: MapKind.vector, minZoom: _, :final maxZoom) => maxZoom,
      _ => null,
    };

/// The tiles of the map archive at [path]; null when there is no such file,
/// or its tiles are of neither kind.
Future<MapTiles?> mapTilesIn(String path) async {
  if (!File(path).existsSync()) return null;
  final archive = await PmTilesArchive.from(path);
  try {
    final header = archive.header;
    final kind = switch (header.tileType) {
      TileType.png || TileType.jpeg || TileType.webp => MapKind.raster,
      TileType.mvt => MapKind.vector,
      _ => null,
    };
    if (kind == null) return null;
    return (kind: kind, minZoom: header.minZoom, maxZoom: header.maxZoom);
  } finally {
    await archive.close();
  }
}
