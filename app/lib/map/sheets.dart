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

/// The sheets at the center of [sight] that it needs, coarse to fine.
Set<Sheet> centerSheets(MapSight sight) => {
  for (final zoom in _gridsNeeded(sight)) sheetAt(sight.center, zoom),
};

/// The sheets [sight] needs, the most needed first: those at its center, then
/// the rest, each coarse to fine.
Set<Sheet> sheetsNeeded(MapSight sight) => {
  ...centerSheets(sight),
  for (final zoom in _gridsNeeded(sight)) ..._sheetsIn(sight, zoom),
};

Iterable<Sheet> _sheetsIn(MapSight sight, int zoom) sync* {
  final northWest = _tileAt(sight.northWest, zoom);
  final southEast = _tileAt(sight.southEast, zoom);
  for (var row = northWest.row; row <= southEast.row; row++) {
    for (var c = northWest.column; c <= southEast.column; c++) {
      yield (zoom: zoom, column: c % (1 << zoom), row: row);
    }
  }
}

/// The advisory due for [sight], where the place it centers on lacks a sheet
/// it needs, by the [trouble] with the finest such, null for none.
Advisory? detailAdvisory(
  MapSight sight,
  FetchFailure? Function(Sheet sheet) trouble,
) {
  final troubles = [
    for (final zoom in _gridsNeeded(sight))
      ?trouble(sheetAt(sight.center, zoom)),
  ];
  return switch (troubles.lastOrNull) {
    null => null,
    FetchFailure.notServed => Advisory.noDetail,
    _ => Advisory.detailNotReached,
  };
}

/// How long to wait before asking again for an archive that was refused.
const _refusedFor = Duration(minutes: 1);

/// How long to wait before asking for anything again after the service gave
/// no answer: at first, and at most, each wait being twice the last.
const _silentFor = Duration(seconds: 10);
const _silentForAtMost = Duration(minutes: 1);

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

/// One of the archives of a sheet.
typedef Piece = ({Sheet sheet, Archive archive});

/// The sheets the phone holds under [dir], and the one on its way. One
/// archive is fetched at a time, so that on a slow connection the one needed
/// most gets all of it.
class Sheets {
  Sheets({
    required this.dir,
    required this.fetch,
    required this.onChange,
    this.clock = DateTime.now,
  });

  final String dir;

  /// Fetches an archive into a directory, telling `onGain` whenever more of it
  /// comes, and how much of the whole is here. Throws a [FetchFailure], and may be abandoned by closing the
  /// client.
  final Future<void> Function(
    HttpClient client,
    Piece piece,
    String dir, {
    required void Function(double fraction) onGain,
  })
  fetch;

  /// Called when what is held changed, or the trouble with what is not.
  final void Function() onChange;

  final DateTime Function() clock;

  /// What the map of each sheet on the phone holds.
  Map<Sheet, MapTiles> get held => Map.unmodifiable(_held);
  final _held = <Sheet, MapTiles>{};

  /// Whether the phone holds [sheet]'s elevations.
  bool hasElevations(Sheet sheet) => _elevations.contains(sheet);
  final _elevations = <Sheet>{};

  /// The deepest zoom of the contours of each sheet the phone holds them of.
  Map<Sheet, int> get contours => Map.unmodifiable(_contours);
  final _contours = <Sheet, int>{};

  /// Why each piece the service answered for did not come, and when.
  final _refused = <Piece, ({FetchFailure why, DateTime at})>{};

  /// How long to ask for nothing, and until when, once the service gave no
  /// answer; null since it last gave one.
  ({Duration pause, DateTime until})? _silence;

  /// The sheets to fetch, the most needed first.
  Set<Sheet> _needed = const {};

  /// The piece on its way.
  ({Piece piece, HttpClient client})? _current;

  /// How much of [_current] is here, in percent; null until some of it comes.
  int? _percent;

  /// How much of the map now coming is here, in percent; null when none is
  /// coming, though one may have been asked for.
  int? get mapPercent => switch (_current) {
    (piece: (sheet: _, archive: Archive.map), client: _) => _percent,
    _ => null,
  };

  /// Whether [_current] was abandoned, its failure saying nothing of the
  /// service.
  bool _abandoned = false;

  void _abandon() {
    _abandoned = true;
    _current?.client.close(force: true);
  }

  /// The fetching of all there is to fetch, while it goes on.
  Future<void>? _running;

  /// Why [sheet]'s map is not on the phone; null when it is, or may be on its
  /// way.
  FetchFailure? trouble(Sheet sheet) => _held.containsKey(sheet)
      ? null
      : _refused[(sheet: sheet, archive: Archive.map)]?.why ??
            (_silence == null ? null : FetchFailure.noAnswer);

  String fileOf(Sheet sheet, Archive archive) =>
      p.join(dir, sheetPath(sheet), archive.fileName);

  /// Finds the sheets already on the phone, but for any it cannot draw.
  Future<void> open() async {
    for (final found in Directory(dir).listSync(recursive: true)) {
      if (p.split(p.relative(found.path, from: dir)) case [
        final zoom,
        final column,
        final row,
        final name,
      ]) {
        final sheet = (
          zoom: int.parse(zoom),
          column: int.parse(column),
          row: int.parse(row),
        );
        for (final archive in Archive.values) {
          if (archive.fileName == name) {
            try {
              await _hold((sheet: sheet, archive: archive));
            } on FetchFailure {
              continue;
            }
          }
        }
      }
    }
    onChange();
  }

  /// Holds [piece], its file being there. Throws
  /// [FetchFailure.notUnderstood] for one the app cannot draw.
  Future<void> _hold(Piece piece) async {
    final (:sheet, :archive) = piece;
    switch (archive) {
      case Archive.map:
        final tiles = await mapTilesIn(fileOf(sheet, archive));
        if (tiles == null) throw FetchFailure.notUnderstood;
        _held[sheet] = tiles;
      case Archive.contours:
        final deepest = await contoursDepth(fileOf(sheet, archive));
        if (deepest == null) throw FetchFailure.notUnderstood;
        _contours[sheet] = deepest;
      case Archive.elevation:
        _elevations.add(sheet);
    }
  }

  /// Fetches what the phone lacks of the [needed] sheets, the most needed
  /// first. What is on its way is put off for them where its sheet is not one
  /// of them, or for a map at the [center] where it is not.
  void want(Set<Sheet> needed, {Set<Sheet> center = const {}}) {
    _needed = needed;
    final next = _next();
    if (next == null) return;
    switch (_current) {
      case null:
        _running ??= _run();
      case (:final piece, client: _):
        if (!needed.contains(piece.sheet) ||
            piece.archive.index > next.archive.index ||
            next.archive == Archive.map &&
                center.contains(next.sheet) &&
                !center.contains(piece.sheet)) {
          _abandon();
        }
    }
  }

  /// The next piece to ask for now, if any: every map before any contours, the
  /// finest first, and those before any elevations, both only for the maps
  /// held.
  Piece? _next() {
    final now = clock();
    if (_silence case (pause: _, :final until) when now.isBefore(until)) {
      return null;
    }
    bool due(Piece piece) => switch (_refused[piece]) {
      (why: _, :final at) => now.difference(at) >= _refusedFor,
      null => true,
    };
    return [
      for (final sheet in _needed)
        if (!_held.containsKey(sheet)) (sheet: sheet, archive: Archive.map),
      for (final zoom in sheetZooms.reversed)
        for (final sheet in _needed)
          if (sheet.zoom == zoom &&
              _held.containsKey(sheet) &&
              !_contours.containsKey(sheet))
            (sheet: sheet, archive: Archive.contours),
      for (final sheet in _needed)
        if (sheet.zoom == sheetZooms.last &&
            _held.containsKey(sheet) &&
            !hasElevations(sheet))
          (sheet: sheet, archive: Archive.elevation),
    ].where(due).firstOrNull;
  }

  Future<void> _run() async {
    for (var piece = _next(); piece != null; piece = _next()) {
      final client = fetchClient();
      _abandoned = false;
      _current = (piece: piece, client: client);
      _percent = null;
      try {
        final coming = piece;
        await fetch(
          client,
          piece,
          p.join(dir, sheetPath(piece.sheet)),
          onGain: (fraction) => _comes(coming, fraction),
        );
        await _hold(piece);
        _refused.remove(piece);
        _silence = null;
      } on FetchFailure catch (why) {
        if (!_abandoned) _failed(piece, why);
      } finally {
        client.close(force: true);
        _current = null;
      }
      onChange();
    }
    _running = null;
  }

  /// Ends the trouble with [piece] and with the service, [fraction] of it
  /// having come.
  void _comes(Piece piece, double fraction) {
    final percent = (fraction * 100).floor();
    if (percent == _percent) return;
    _percent = percent;
    _silence = null;
    _refused.remove(piece);
    onChange();
  }

  void _failed(Piece piece, FetchFailure why) {
    switch (why) {
      case FetchFailure.interrupted:
        _silence = null;
      case FetchFailure.noAnswer:
        final pause = switch (_silence) {
          (:final pause, until: _) when pause * 2 < _silentForAtMost =>
            pause * 2,
          null => _silentFor,
          _ => _silentForAtMost,
        };
        _silence = (pause: pause, until: clock().add(pause));
      case FetchFailure.keyRefused ||
          FetchFailure.notServed ||
          FetchFailure.notUnderstood ||
          FetchFailure.damaged ||
          FetchFailure.notWritten:
        _refused[piece] = (why: why, at: clock());
        _silence = null;
    }
  }

  /// Abandons what is on its way, and deletes [dir]. Nothing may be asked of
  /// these sheets any more.
  Future<void> discard() async {
    _needed = const {};
    _abandon();
    await _running;
    await Directory(dir).delete(recursive: true);
  }
}
