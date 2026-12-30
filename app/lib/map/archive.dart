/// What a map archive holds. No Flutter.
library;

import 'dart:io';

import 'package:pmtiles/pmtiles.dart';

import '../advisories/advisories.dart';

/// What a map archive's tiles are, and so which style draws it.
enum MapKind { raster, vector }

/// The credit due for a map of [kind], by whose style draws it.
Advisory creditFor(MapKind kind) => switch (kind) {
  MapKind.raster => Advisory.landSurveyCredit,
  MapKind.vector => Advisory.openStreetMapCredit,
};

/// The kind of the map archive at [path]; null when there is no such file,
/// or its tiles are of neither kind.
Future<MapKind?> mapKindOf(String path) async {
  if (!File(path).existsSync()) return null;
  final archive = await PmTilesArchive.from(path);
  try {
    return switch (archive.header.tileType) {
      TileType.png || TileType.jpeg || TileType.webp => MapKind.raster,
      TileType.mvt => MapKind.vector,
      _ => null,
    };
  } finally {
    await archive.close();
  }
}
