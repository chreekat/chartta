/// The detailed map in sheets: which the display needs, which the phone
/// holds, and fetching the ones it lacks. No Flutter.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../advisories/advisories.dart';
import '../credits/credits.dart';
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

/// How long what the service said it has of a sheet is taken to be so.
const _servedFor = Duration(days: 1);

/// How long to wait before asking again for anything newer than what is here,
/// after that failed in any way.
const _newerFailedFor = Duration(hours: 1);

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

/// What to ask the service for something for, the most pressing first: a map
/// the phone lacks, what goes with a map it holds, or to replace what it holds
/// with something newer.
enum Need { map, contours, elevation, newer }

/// Whether the phone's connection is paid for by the byte, as far as it knows.
enum Network { metered, unmetered }

/// The sheets the phone holds under [dir], and the one on its way. What is
/// held is drawn until something newer is here whole. One archive is fetched at
/// a time, so that on a slow connection the one needed most gets all of it.
class Sheets {
  Sheets({
    required this.dir,
    required this.ask,
    required this.fetch,
    required this.onChange,
    this.clock = DateTime.now,
  });

  final String dir;

  /// Asks what the service has of a sheet. Throws a [FetchFailure], and may be
  /// abandoned by closing the client.
  final Future<Archives> Function(HttpClient client, Sheet sheet) ask;

  /// Fetches an archive into a directory, telling `onGain` whenever more of it
  /// comes, and how much of the whole is here. Throws a [FetchFailure], and may be abandoned by closing the
  /// client.
  final Future<void> Function(
    HttpClient client,
    Archive archive,
    ServedArchive served,
    String dir, {
    required void Function(double fraction) onGain,
  })
  fetch;

  /// Called when what is held changed, or the trouble with what is not.
  final void Function() onChange;

  final DateTime Function() clock;

  /// The hash of each piece on the phone, and whose its data is.
  final _here = <Piece, ({String sha256, List<Attribution> credits})>{};

  /// Whose the data on the phone is, by the archives it is in.
  Map<Archive, Set<Attribution>> get attributions => {
    for (final archive in Archive.values)
      archive: {
        for (final MapEntry(key: piece, value: (sha256: _, :credits))
            in _here.entries)
          if (piece.archive == archive) ...credits,
      },
  };

  /// What the map of each sheet on the phone holds.
  Map<Sheet, MapKind> get held => Map.unmodifiable(_held);
  final _held = <Sheet, MapKind>{};

  /// Whether the phone holds [sheet]'s elevations.
  bool hasElevations(Sheet sheet) =>
      _here.containsKey((sheet: sheet, archive: Archive.elevation));

  /// The deepest zoom of the contours of each sheet the phone holds them of.
  Map<Sheet, int> get contours => Map.unmodifiable(_contours);
  final _contours = <Sheet, int>{};

  /// What the service last said it has of each sheet, and when.
  final _served = <Sheet, ({Archives archives, DateTime at})>{};

  /// The hashes of the archives that came and the app cannot draw.
  final _unusable = <String>{};

  /// Why each piece the service answered for did not come, or anything newer
  /// for it, and when.
  final _refused = <Piece, ({FetchFailure why, DateTime at})>{};

  /// How long to ask for nothing, and until when, once the service gave no
  /// answer; null since it last gave one.
  ({Duration pause, DateTime until})? _silence;

  /// The sheets to fetch, the most needed first.
  Set<Sheet> _needed = const {};

  /// Whether it may cost to replace what is held.
  Network _network = Network.metered;

  /// The piece on its way, or whose sheet the service is being asked about.
  ({Need need, Piece piece, HttpClient client})? _current;

  /// How much of [_current] is here, in percent; null until some of it comes.
  int? _percent;

  /// How much of the map now coming is here, in percent; null when none that
  /// the phone lacks is coming, though one may have been asked for.
  int? get mapPercent => _current?.need == Need.map ? _percent : null;

  /// Whether [_current] was abandoned, its failure saying nothing of the
  /// service.
  bool _abandoned = false;

  void _abandon() {
    _abandoned = true;
    _current?.client.close(force: true);
  }

  /// The fetching of all there is to fetch, while it goes on.
  Future<void>? _running;

  /// Until there is nothing to fetch for now.
  Future<void> get settled => _running ?? Future.value();

  /// Why [sheet]'s map is not on the phone; null when it is, or may be on its
  /// way.
  FetchFailure? trouble(Sheet sheet) => _held.containsKey(sheet)
      ? null
      : _refused[(sheet: sheet, archive: Archive.map)]?.why ??
            (_silence == null ? null : FetchFailure.noAnswer);

  String _dirOf(Sheet sheet) => p.join(dir, sheetPath(sheet));

  /// The file the phone holds [sheet]'s [archive] in.
  String fileOf(Sheet sheet, Archive archive) => p.join(
    _dirOf(sheet),
    archiveFile(archive, _here[(sheet: sheet, archive: archive)]!.sha256),
  );

  /// Finds the pieces already on the phone, the newest of each that the app can
  /// draw, and deletes all else but what is partly here.
  Future<void> open() async {
    await _nameByHash();
    final files = [
      for (final found in Directory(dir).listSync(recursive: true))
        if (found is File && p.extension(found.path) != '.part') found,
    ];
    final newestFirst = [
      for (final file in files) (file: file, at: file.lastModifiedSync()),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final kept = <String>{};
    for (final (:file, at: _) in newestFirst) {
      if (_pieceIn(file.path) case (:final piece, :final sha256)
          when !_here.containsKey(piece)) {
        try {
          await _hold(piece, sha256);
        } on FetchFailure {
          continue;
        }
        kept
          ..add(file.path)
          ..add(
            p.join(_dirOf(piece.sheet), creditsFile(piece.archive, sha256)),
          );
      }
    }
    for (final file in files) {
      if (!kept.contains(file.path)) file.deleteSync();
    }
    onChange();
  }

  /// Renames the archives an older app kept, each under its kind alone.
  Future<void> _nameByHash() async {
    for (final file in Directory(dir).listSync(recursive: true)) {
      for (final archive in Archive.values) {
        if (p.basename(file.path) != '${archive.name}.pmtiles') continue;
        final name = archiveFile(archive, await sha256Of(file.path));
        file.renameSync(p.join(p.dirname(file.path), name));
      }
    }
  }

  /// The piece that the file at [path] is, and its hash; null for any other
  /// file.
  ({Piece piece, String sha256})? _pieceIn(String path) {
    if (p.split(p.relative(path, from: dir)) case [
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
        final sha256 = p.basenameWithoutExtension(name).split('-').last;
        if (name == archiveFile(archive, sha256)) {
          return (piece: (sheet: sheet, archive: archive), sha256: sha256);
        }
      }
    }
    return null;
  }

  /// Holds [piece] in its archive of hash [sha256], the file being there, in
  /// place of any other. Throws [FetchFailure.notUnderstood] for one the app
  /// cannot draw, and what was held stays so.
  Future<void> _hold(Piece piece, String sha256) async {
    final (:sheet, :archive) = piece;
    final path = p.join(_dirOf(sheet), archiveFile(archive, sha256));
    switch (archive) {
      case Archive.map:
        final kind = await mapKindOf(path);
        if (kind == null) throw FetchFailure.notUnderstood;
        _held[sheet] = kind;
      case Archive.contours:
        final deepest = await contoursDepth(path);
        if (deepest == null) throw FetchFailure.notUnderstood;
        _contours[sheet] = deepest;
      case Archive.elevation:
    }
    _here[piece] = (
      sha256: sha256,
      credits: creditsKept(archive, sha256, dir: _dirOf(sheet)),
    );
  }

  /// Fetches what the phone lacks of the [needed] sheets, the most needed
  /// first, then what the service has newer of them, the archives only while
  /// the [network] is unmetered. What is on its way is put off for them where
  /// its sheet is not one of them, for something more pressing, or for a map at
  /// the [center] where it is not.
  void want(
    Set<Sheet> needed, {
    Set<Sheet> center = const {},
    Network network = Network.metered,
  }) {
    _needed = needed;
    _network = network;
    final next = _next();
    switch (_current) {
      case null:
        if (next != null) _running ??= _run();
      case (need: Need.newer, piece: _, client: _)
          when network == Network.metered && _percent != null:
        _abandon();
      case (:final need, :final piece, client: _) when next != null:
        if (!needed.contains(piece.sheet) ||
            need.index > next.need.index ||
            next.need == Need.map &&
                center.contains(next.piece.sheet) &&
                !center.contains(piece.sheet)) {
          _abandon();
        }
    }
  }

  /// Whether the service lately said what it has of [sheet].
  bool _known(Sheet sheet) => switch (_served[sheet]) {
    (archives: _, :final at) => clock().difference(at) < _servedFor,
    null => false,
  };

  /// Whether the service has another archive for [piece] than the phone, one
  /// the app can draw as far as it knows.
  bool _differs(Piece piece) =>
      switch (_served[piece.sheet]?.archives[piece.archive]) {
        (url: _, :final sha256, size: _, credits: _) =>
          sha256 != _here[piece]?.sha256 && !_unusable.contains(sha256),
        null => false,
      };

  /// The next piece to ask for now, if any: every map before any contours,
  /// those before any elevations, both only for the maps held, and anything
  /// newer last.
  ({Need need, Piece piece})? _next() {
    final now = clock();
    if (_silence case (pause: _, :final until) when now.isBefore(until)) {
      return null;
    }
    bool due(({Need need, Piece piece}) wanted) {
      final (:need, :piece) = wanted;
      if (_known(piece.sheet) && !_differs(piece)) return false;
      return switch (_refused[piece]) {
        (why: _, :final at) =>
          now.difference(at) >=
              (need == Need.newer ? _newerFailedFor : _refusedFor),
        null => true,
      };
    }

    return [
      for (final sheet in _needed)
        if (!_held.containsKey(sheet))
          (need: Need.map, piece: (sheet: sheet, archive: Archive.map)),
      for (final (need, archive) in [
        (Need.contours, Archive.contours),
        (Need.elevation, Archive.elevation),
      ])
        for (final sheet in _needed)
          if (sheet.zoom == sheetZooms.last &&
              _held.containsKey(sheet) &&
              !_here.containsKey((sheet: sheet, archive: archive)))
            (need: need, piece: (sheet: sheet, archive: archive)),
      for (final archive in Archive.values)
        for (final sheet in _needed)
          if (_here.containsKey((sheet: sheet, archive: archive)) &&
              (_known(sheet)
                  ? _network == Network.unmetered
                  : archive == Archive.map))
            (need: Need.newer, piece: (sheet: sheet, archive: archive)),
    ].where(due).firstOrNull;
  }

  Future<void> _run() async {
    for (var next = _next(); next != null; next = _next()) {
      final (:need, :piece) = next;
      final client = fetchClient();
      _abandoned = false;
      _current = (need: need, piece: piece, client: client);
      _percent = null;
      try {
        if (_known(piece.sheet)) {
          await _bring(client, piece);
          _refused.remove(piece);
          _silence = null;
        } else {
          await _ask(client, piece.sheet);
        }
      } on FetchFailure catch (why) {
        if (!_abandoned) _failed(need, piece, why);
      } finally {
        client.close(force: true);
        _current = null;
      }
      onChange();
    }
    _running = null;
  }

  /// Asks what the service has of [sheet], and takes its word for whose the
  /// data already here is. What is partly here of any other archive goes.
  Future<void> _ask(HttpClient client, Sheet sheet) async {
    final Archives archives;
    try {
      archives = await ask(client, sheet);
    } on FetchFailure catch (why) {
      // Withdrawn, but the phone keeps what it holds.
      if (why != FetchFailure.notServed || !_held.containsKey(sheet)) rethrow;
      _served[sheet] = (archives: const {}, at: clock());
      return;
    }
    _served[sheet] = (archives: archives, at: clock());
    try {
      for (final MapEntry(key: archive, value: served) in archives.entries) {
        final piece = (sheet: sheet, archive: archive);
        if (_here[piece]?.sha256 != served.sha256) continue;
        keepCredits(archive, served, dir: _dirOf(sheet));
        _here[piece] = (sha256: served.sha256, credits: served.credits);
      }
      final parts = {
        for (final served in archives.values) '${served.sha256}.part',
      };
      if (!Directory(_dirOf(sheet)).existsSync()) return;
      for (final file in Directory(_dirOf(sheet)).listSync()) {
        final name = p.basename(file.path);
        if (p.extension(name) == '.part' && !parts.contains(name)) {
          file.deleteSync();
        }
      }
    } on FileSystemException {
      throw FetchFailure.notWritten;
    }
  }

  /// Fetches the archive the service has for [piece], and holds it.
  Future<void> _bring(HttpClient client, Piece piece) async {
    final (:sheet, :archive) = piece;
    final served = _served[sheet]!.archives[archive]!;
    await fetch(
      client,
      archive,
      served,
      _dirOf(sheet),
      onGain: (fraction) => _comes(piece, fraction),
    );
    try {
      await _hold(piece, served.sha256);
    } on FetchFailure {
      _unusable.add(served.sha256);
      rethrow;
    }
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

  void _failed(Need need, Piece piece, FetchFailure why) {
    // What the phone holds serves, so this says nothing of what it lacks.
    if (need == Need.newer && why != FetchFailure.interrupted) {
      _refused[piece] = (why: why, at: clock());
      return;
    }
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
        // An archive that did not come may since have been replaced.
        if (_differs(piece)) _served.remove(piece.sheet);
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
