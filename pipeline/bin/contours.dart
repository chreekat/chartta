import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:pipeline/contours.dart';
import 'package:pipeline/tiles.dart';
import 'package:pmtiles/pmtiles.dart' hide Tile;

/// Traces the contours of each finest sheet from an elevation archive, into
/// `<out>/<zoom>/<column>/<row>/contours.pmtiles`.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Directory of the sheets', mandatory: true)
    ..addOption('elevation', help: 'The elevation archive', mandatory: true)
    ..addOption('bbox', help: 'west,south,east,north', defaultsTo: testAreaBBox)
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
      zoom: sheetZooms.last,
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
      await _trace(smoothed(ground), sheet, dir: dir, tmp: tmp.path);
      stdout.writeln(dir);
    }
  } finally {
    await archive.close();
    tmp.deleteSync(recursive: true);
  }
}

/// Traces [ground]'s contours and tiles those on [sheet] into [dir], by way of
/// files in [tmp].
Future<void> _trace(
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
    '-i', '${contourSteps.values.last}',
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
        .map(tiledFrom)
        .where((line) => line != null)
        .map((line) => '$line\n')
        .transform(utf8.encoder),
  );
  await sink.close();
  await _run('tippecanoe', [
    '--quiet',
    '--force',
    '--output=${p.join(dir, 'contours.pmtiles')}',
    '--layer=contour',
    '--minimum-zoom=${contourSteps.keys.first}',
    '--maximum-zoom=${contourSteps.keys.last}',
    '--clip-bounding-box=${boundsMetadata(inset(boundsOf(sheet)))}',
    '--read-parallel',
    // No line may go missing where they are many.
    '--no-feature-limit',
    '--no-tile-size-limit',
    lines,
  ]);
}

Future<void> _run(String program, List<String> arguments) async {
  final result = await Process.run(program, arguments);
  if (result.exitCode != 0) {
    stderr.writeln('$program failed: ${result.stderr}');
    exit(result.exitCode);
  }
}
