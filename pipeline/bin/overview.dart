import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:pipeline/protomaps.dart';

/// The deepest zoom of the overview: one more triples its size, to 45 MB.
const overviewZoom = 5;

/// Cuts the low zooms of the whole world, the map the app ships with, out of
/// the newest OpenStreetMap build.
Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'out',
      help: 'The archive to write',
      defaultsTo: '../app/assets/map/overview.pmtiles',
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
    '--maxzoom=$overviewZoom',
  ], mode: ProcessStartMode.inheritStdio);
  exitCode = await extract.exitCode;
}
