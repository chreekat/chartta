import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pipeline/protomaps.dart';
import 'package:pipeline/tiles.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Output directory', mandatory: true)
    ..addOption('name', help: 'Base name of the file', defaultsTo: 'pallas')
    ..addOption(
      'bbox',
      help: 'west,south,east,north, widened to whole sheets',
      defaultsTo: testAreaBBox,
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final build = latestBuild(await http.read(buildsUrl));
  stdout.writeln('OpenStreetMap build: $build');
  Directory(args.option('out')!).createSync(recursive: true);
  final path = p.join(
    args.option('out')!,
    '${args.option('name')}-osm.pmtiles',
  );
  // Fetches only the tiles of the bounding box, by range requests.
  final extract = await Process.start('pmtiles', [
    'extract',
    '$build',
    path,
    '--bbox=${boundsMetadata(wholeSheets(parseBBox(args.option('bbox')!), sheetZoom: sheetZooms.last))}',
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await extract.exitCode;
}
