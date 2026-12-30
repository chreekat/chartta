/// The detailed map in sheets: which the display needs, which the phone
/// holds, and fetching the ones it lacks. No Flutter.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../advisories/advisories.dart';
import '../elevation/elevation.dart';
import '../geo/geo.dart';
import 'archive.dart';
import 'fetch.dart';

/// The zooms of the grids sheets are cut on, coarse to fine: a sheet is one
/// Web Mercator tile of a grid, and the tiles below it down to the next grid.
/// The one sheet of the first is the overview of the world. The pipeline's
/// `sheetZooms` are the others.
const sheetZooms = [0, 6, 9];

/// A sheet, by its tile.
typedef Sheet = ({int zoom, int column, int row});

/// Where [sheet] is kept, under the app's directory and the service's alike.
String sheetPath(Sheet sheet) => '${sheet.zoom}/${sheet.column}/${sheet.row}';

/// The sheet of the grid at [zoom] that [place] is on.
Sheet sheetAt(Place place, int zoom) {
  final (:column, :row) = _tileAt(place, zoom);
  return (zoom: zoom, column: column % (1 << zoom), row: row);
}

/// The tile at [zoom] that [place] is on, or is nearest to where it is past
/// the poleward edges of Web Mercator, its column uncounted past the
/// antimeridian.
({int column, int row}) _tileAt(Place place, int zoom) {
  const edge = 85.05;
  final (:column, :row, x: _, y: _) = tilePoint(
    Place(lat: place.lat.clamp(-edge, edge), lon: place.lon),
    zoom,
  );
  return (column: column, row: row);
}

/// What the display shows of the Earth: its center and its corners, the
/// east one past 180 degrees where the display crosses the antimeridian.
typedef MapSight = ({
  double zoom,
  Place center,
  Place northWest,
  Place southEast,
});

/// The grids whose sheets [sight] needs, coarse to fine. A grid is needed
/// once the display is no larger than a few of its sheets.
Iterable<int> _gridsNeeded(MapSight sight) =>
    sheetZooms.where((zoom) => zoom <= sight.zoom);

/// The sheets [sight] needs, coarse to fine, in each grid that at its center
/// first.
Set<Sheet> sheetsNeeded(MapSight sight) => {
  for (final zoom in _gridsNeeded(sight)) ..._sheetsIn(sight, zoom),
};

Iterable<Sheet> _sheetsIn(MapSight sight, int zoom) sync* {
  yield sheetAt(sight.center, zoom);
  final northWest = _tileAt(sight.northWest, zoom);
  final southEast = _tileAt(sight.southEast, zoom);
  for (var row = northWest.row; row <= southEast.row; row++) {
    for (var c = northWest.column; c <= southEast.column; c++) {
      yield (zoom: zoom, column: c % (1 << zoom), row: row);
    }
  }
}

/// The advisory due for [sight], where the place it centers on lacks a sheet
/// it needs, by why the finest such did not come, of [failures].
Advisory? detailAdvisory(MapSight sight, Map<Sheet, FetchFailure> failures) {
  final lacking = [
    for (final zoom in _gridsNeeded(sight))
      ?failures[sheetAt(sight.center, zoom)],
  ];
  return switch (lacking.lastOrNull) {
    null => null,
    FetchFailure.notServed => Advisory.noDetail,
    _ => Advisory.detailNotReached,
  };
}

/// How long after [failure] to ask for a sheet again.
Duration retryAfter(FetchFailure failure) => switch (failure) {
  FetchFailure.noAnswer => const Duration(seconds: 10),
  _ => const Duration(minutes: 1),
};

/// The directory under [root] to keep sheets in: the newest made by
/// [newSheetsDir], what an unfinished [Sheets.discard] left of others being
/// deleted.
String sheetsDir(String root) {
  final dir = Directory(root)..createSync(recursive: true);
  final made = dir.listSync()..sort((a, b) => _madeAt(a).compareTo(_madeAt(b)));
  if (made.isEmpty) return newSheetsDir(root);
  final newest = made.removeLast();
  for (final old in made) {
    old.deleteSync(recursive: true);
  }
  return newest.path;
}

int _madeAt(FileSystemEntity dir) => int.parse(p.basename(dir.path));

/// Makes a directory under [root] that holds no sheet, at a path never used
/// before: MapLibre remembers what an archive at a path held.
String newSheetsDir(String root) {
  final dir = Directory(
    p.join(root, '${DateTime.now().microsecondsSinceEpoch}'),
  )..createSync(recursive: true);
  return dir.path;
}

/// The sheets the phone holds under [dir], and those on their way.
class Sheets {
  Sheets({required this.dir, required this.fetch, required this.onChange});

  final String dir;

  /// Fetches a sheet's archives into a directory. Throws a [FetchFailure].
  final Future<void> Function(Sheet sheet, String dir) fetch;

  /// Called when [held] or [failures] changed.
  final void Function() onChange;

  /// What the map of each sheet on the phone holds.
  Map<Sheet, MapKind> get held => Map.unmodifiable(_held);
  final _held = <Sheet, MapKind>{};

  /// Why each sheet asked for and not held did not come, the last time.
  Map<Sheet, FetchFailure> get failures => {
    for (final MapEntry(:key, :value) in _failures.entries) key: value.why,
  };
  final _failures = <Sheet, ({FetchFailure why, DateTime at})>{};

  final _fetching = <Sheet, Future<void>>{};

  String archiveOf(Sheet sheet, String name) =>
      p.join(dir, sheetPath(sheet), name);

  /// Finds the sheets already on the phone.
  Future<void> open() async {
    final root = Directory(dir);
    if (!root.existsSync()) return;
    for (final found in root.listSync(recursive: true)) {
      if (p.basename(found.path) != archiveNames.map) continue;
      if (p.split(p.relative(found.path, from: dir)) case [
        final zoom,
        final column,
        final row,
        _,
      ]) {
        await _hold((
          zoom: int.parse(zoom),
          column: int.parse(column),
          row: int.parse(row),
        ));
      }
    }
    onChange();
  }

  /// Holds [sheet], if its map is one the app can draw.
  Future<void> _hold(Sheet sheet) async {
    final kind = await mapKindOf(archiveOf(sheet, archiveNames.map));
    if (kind != null) _held[sheet] = kind;
  }

  /// Fetches the [needed] sheets neither held nor on their way, but for one
  /// that failed too short a time before [now].
  void want(Set<Sheet> needed, DateTime now) {
    for (final sheet in needed) {
      if (_held.containsKey(sheet) || _fetching.containsKey(sheet)) continue;
      if (_failures[sheet] case (:final why, :final at)
          when now.difference(at) < retryAfter(why)) {
        continue;
      }
      _fetching[sheet] = _fetch(sheet);
    }
  }

  /// Deletes [dir], once the sheets on their way have come. Nothing may be
  /// asked of these sheets any more.
  Future<void> discard() async {
    await Future.wait(_fetching.values);
    await Directory(dir).delete(recursive: true);
  }

  Future<void> _fetch(Sheet sheet) async {
    try {
      await fetch(sheet, p.join(dir, sheetPath(sheet)));
      await _hold(sheet);
      _failures.remove(sheet);
    } on FetchFailure catch (why) {
      _failures[sheet] = (why: why, at: DateTime.now());
    } finally {
      unawaited(_fetching.remove(sheet));
    }
    onChange();
  }
}
