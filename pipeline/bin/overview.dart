import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:pipeline/protomaps.dart';
import 'package:pipeline/tiles.dart';

/// Cuts the overview, the sheet of the whole world's low zooms, out of the
/// newest OpenStreetMap build.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'out',
      help: 'The archive to write',
      defaultsTo: 'out/sheets/0/0/0/map.pmtiles',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final build = latestBuild(await http.read(buildsUrl));
  stdout.writeln('OpenStreetMap build: $build');
  final out = File(args.option('out')!)..parent.createSync(recursive: true);
  final extract = await Process.start('pmtiles', [
    'extract',
    '$build',
    out.path,
    '--maxzoom=${sheetZooms.first - 1}',
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await extract.exitCode;
}
