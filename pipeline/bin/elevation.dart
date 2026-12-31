import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:pipeline/tiles.dart';

/// Mapterhorn's terrain tiles of the planet, zooms 0 to 12: open terrain
/// models merged into one Terrarium-encoded archive.
const planet = 'https://download.mapterhorn.com/planet.pmtiles';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Output directory', mandatory: true)
    ..addOption('name', help: 'Base name of the file', defaultsTo: 'pallas')
    ..addOption(
      'bbox',
      help: 'west,south,east,north, widened to whole sheets',
      defaultsTo: testAreaBBox,
    )
    ..addOption(
      'grid',
      help: 'Zoom of the grid of the sheets, none finer being cut',
      allowed: gridZooms.map((zoom) => '$zoom'),
      defaultsTo: '${gridZooms.last}',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  Directory(args.option('out')!).createSync(recursive: true);
  final path = p.join(
    args.option('out')!,
    '${args.option('name')}-elevation.pmtiles',
  );
  final grid = int.parse(args.option('grid')!);
  // Fetches only the tiles of the bounding box, by range requests.
  final extract = await Process.start('pmtiles', [
    'extract',
    planet,
    path,
    '--bbox=${boundsMetadata(wholeSheets(parseBBox(args.option('bbox')!), sheetZoom: grid))}',
    if (deepestIn(grid) case final zoom?) '--maxzoom=$zoom',
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await extract.exitCode;
}
