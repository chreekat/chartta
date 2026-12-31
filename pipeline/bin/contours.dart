import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:pipeline/contours.dart';
import 'package:pipeline/tiles.dart';
import 'package:pmtiles/pmtiles.dart' hide Tile;

/// Traces the contours of each sheet of a grid from an elevation archive, into
/// `<out>/<zoom>/<column>/<row>/contours.pmtiles`.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Directory of the sheets', mandatory: true)
    ..addOption('elevation', help: 'The elevation archive', mandatory: true)
    ..addOption('bbox', help: 'west,south,east,north', defaultsTo: testAreaBBox)
    ..addOption(
      'grid',
      help: 'Zoom of the grid of the sheets',
      allowed: gridZooms.map((zoom) => '$zoom'),
      defaultsTo: '${gridZooms.last}',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final archive = await PmTilesArchive.from(args.option('elevation')!);
  final tmp = Directory.systemTemp.createTempSync('contours-');
  try {
    for (final sheet in tilesCovering(
      parseBBox(args.option('bbox')!),
      zoom: int.parse(args.option('grid')!),
    )) {
      final dir = p.join(
        args.option('out')!,
        '${sheet.zoom}',
        '${sheet.column}',
        '${sheet.row}',
      );
      final ground = await groundAround(archive, sheet);
      if (ground == null) {
        stderr.writeln('$dir: no elevations');
        continue;
      }
      Directory(dir).createSync(recursive: true);
      final traced = await _trace(
        smoothed(ground),
        sheet,
        dir: dir,
        tmp: tmp.path,
      );
      switch (traced) {
        case _Traced.lines:
          stdout.writeln(dir);
        case _Traced.nothing:
          stderr.writeln('$dir: no contours');
      }
    }
  } finally {
    await archive.close();
    tmp.deleteSync(recursive: true);
  }
}

/// What tracing a sheet found.
enum _Traced { lines, nothing }

/// Traces [ground]'s contours and tiles those on [sheet] into [dir], by way of
/// files in [tmp]. [dir] gets no archive when there are no lines.
Future<_Traced> _trace(
  Ground ground,
  Tile sheet, {
  required String dir,
  required String tmp,
}) async {
  final raster = p.join(tmp, 'ground.vrt');
  final traced = p.join(tmp, 'traced.geojsonl');
  final lines = p.join(tmp, 'lines.geojsonl');
  if (File(traced).existsSync()) File(traced).deleteSync();
  File(p.join(tmp, 'ground.f32'))
      .writeAsBytesSync(ground.meters.buffer.asUint8List());
  File(raster).writeAsStringSync(virtualRaster(ground, heights: 'ground.f32'));

  await _run('gdal_contour', [
    '-a', 'ele', //
    '-i', '${contourStepAt(deepestContoursIn(sheet.zoom))}',
    '-f', 'GeoJSONSeq',
    raster,
    traced,
  ]);
  final sink = File(lines).openWrite();
  await sink.addStream(
    File(traced)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .map((line) => tiledFrom(line, sheetZoom: sheet.zoom))
        .where((line) => line != null)
        .map((line) => '$line\n')
        .transform(utf8.encoder),
  );
  await sink.close();
  final archive = File(p.join(dir, 'contours.pmtiles'));
  final tiled = await _run(
    'tippecanoe',
    [
      '--quiet',
      '--force',
      '--output=${archive.path}',
      '--layer=contour',
      '--minimum-zoom=${sheet.zoom}',
      '--maximum-zoom=${deepestContoursIn(sheet.zoom)}',
      '--clip-bounding-box=${boundsMetadata(inset(boundsOf(sheet)))}',
      '--read-parallel',
      // No line may go missing where they are many.
      '--no-feature-limit',
      '--no-tile-size-limit',
      lines,
    ],
    accepted: {0, _tippecanoeNoData},
  );
  if (tiled == 0) return _Traced.lines;
  if (archive.existsSync()) archive.deleteSync();
  return _Traced.nothing;
}

/// tippecanoe's exit code when no line is within its bounds.
const _tippecanoeNoData = 110;

/// Runs [program], and exits with its code unless it is among [accepted].
Future<int> _run(
  String program,
  List<String> arguments, {
  Set<int> accepted = const {0},
}) async {
  final result = await Process.run(program, arguments);
  if (!accepted.contains(result.exitCode)) {
    stderr.writeln('$program failed: ${result.stderr}');
    exit(result.exitCode);
  }
  return result.exitCode;
}
