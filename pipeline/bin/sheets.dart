import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:pipeline/tiles.dart';

/// Cuts a map archive and its elevations into sheets, each a directory
/// `<out>/<zoom>/<column>/<row>/` with a map and, on the finest grid, the
/// elevations.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Output directory', mandatory: true)
    ..addOption('map', help: 'The map archive', mandatory: true)
    ..addOption('elevation', help: 'The elevation archive', mandatory: true)
    ..addOption('bbox', help: 'west,south,east,north', defaultsTo: testAreaBBox)
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final bbox = parseBBox(args.option('bbox')!);
  for (final sheet in [
    for (final zoom in sheetZooms) ...tilesCovering(bbox, zoom: zoom),
  ]) {
    final dir = p.join(
      args.option('out')!,
      '${sheet.zoom}',
      '${sheet.column}',
      '${sheet.row}',
    );
    Directory(dir).createSync(recursive: true);
    for (final kind in [
      'map',
      if (sheet.zoom == sheetZooms.last) 'elevation',
    ]) {
      final extract = await Process.run('pmtiles', [
        'extract',
        args.option(kind)!,
        p.join(dir, '$kind.pmtiles'),
        '--bbox=${boundsMetadata(inset(boundsOf(sheet)))}',
        '--minzoom=${sheet.zoom}',
        if (deepestIn(sheet.zoom) case final zoom?) '--maxzoom=$zoom',
      ]);
      if (extract.exitCode != 0) {
        stderr.writeln('$dir: pmtiles extract failed: ${extract.stderr}');
        exit(extract.exitCode);
      }
    }
    stdout.writeln(dir);
  }
}
