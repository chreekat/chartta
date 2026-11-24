// Fills a tile store with the MML raster map of an area, zoom by zoom, and
// prints what it cost. The default area and zoom range are the engine
// bake-off's test slice; see README.md.
//
//   dart run tool/download.dart --key-file ../../.maanmittauslaitos --db tiles.sqlite

import 'dart:io';

import 'package:args/args.dart';
import 'package:chartta_tb_flutter_map/tiles/downloader.dart';
import 'package:chartta_tb_flutter_map/tiles/mml.dart';
import 'package:chartta_tb_flutter_map/tiles/test_area.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_store.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> argv) async {
  final parser = ArgParser()
    ..addOption('db', defaultsTo: 'tiles.sqlite', help: 'SQLite file to fill')
    ..addOption('key-file', help: 'file holding the MML API key; never printed')
    ..addOption('min-zoom', defaultsTo: '${testZooms.min}')
    ..addOption('max-zoom', defaultsTo: '${testZooms.max}')
    ..addOption('concurrency', defaultsTo: '4')
    ..addOption('south', defaultsTo: '${testArea.south}')
    ..addOption('west', defaultsTo: '${testArea.west}')
    ..addOption('north', defaultsTo: '${testArea.north}')
    ..addOption('east', defaultsTo: '${testArea.east}')
    ..addFlag('dry-run', negatable: false, help: 'only count tiles')
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(argv);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final area = BoundingBox(
    south: double.parse(args.option('south')!),
    west: double.parse(args.option('west')!),
    north: double.parse(args.option('north')!),
    east: double.parse(args.option('east')!),
  );
  final zooms = ZoomRange(
    min: int.parse(args.option('min-zoom')!),
    max: int.parse(args.option('max-zoom')!),
  );

  stdout.writeln('area: $area');
  stdout.writeln('planned tiles per zoom:');
  for (final z in zooms.levels) {
    stdout.writeln('  z$z: ${area.tileCountAt(z)}');
  }
  stdout.writeln(
    '  total z${zooms.min}-${zooms.max}: ${area.tileCountOver(zooms)}',
  );
  stdout.writeln(
    '  z${zooms.max + 1} would add: ${area.tileCountAt(zooms.max + 1)}',
  );
  if (args.flag('dry-run')) return;

  final keyFile = args.option('key-file');
  if (keyFile == null) {
    stderr.writeln('--key-file is required for a real download');
    exitCode = 2;
    return;
  }
  final key = MmlApiKey(File(keyFile).readAsStringSync().trim());

  final dbPath = args.option('db')!;
  final store = TileStore.open(dbPath);
  final client = http.Client();
  final downloader = Downloader(
    store: store,
    fetch: MmlWmts.maastokartta.fetcher(client, key),
    concurrency: int.parse(args.option('concurrency')!),
  );

  stdout.writeln();
  stdout.writeln(
    'zoom  tiles  fetched  skipped  payload_MB  wall_s  '
    'lat_med_ms  lat_p95_ms  lat_max_ms',
  );
  var allComplete = true;
  try {
    for (final z in zooms.levels) {
      final report = await downloader.run(area.tilesAt(z).toList());
      stdout.writeln(_row(z, area.tileCountAt(z), report));
      if (report.end is! DownloadComplete) {
        stdout.writeln('stopped: ${_describe(report.end)}');
        allComplete = false;
        break;
      }
    }
  } finally {
    client.close();
    store.close();
  }
  final fileBytes = File(dbPath).lengthSync();
  stdout.writeln();
  stdout.writeln('database: $dbPath, ${_mb(fileBytes)} MB on disk');
  if (!allComplete) exitCode = 1;
}

String _row(int z, int planned, DownloadReport r) {
  final sorted = [...r.latencies]..sort();
  String ms(Duration? d) => d == null ? '-' : '${d.inMilliseconds}';
  Duration? at(double q) =>
      sorted.isEmpty ? null : sorted[((sorted.length - 1) * q).round()];
  return [
    'z$z'.padRight(4),
    '$planned'.padLeft(6),
    '${r.fetched}'.padLeft(8),
    '${r.skipped}'.padLeft(8),
    _mb(r.bytes).padLeft(11),
    (r.wall.inMilliseconds / 1000).toStringAsFixed(1).padLeft(7),
    ms(at(0.5)).padLeft(11),
    ms(at(0.95)).padLeft(11),
    ms(sorted.lastOrNull).padLeft(11),
  ].join(' ');
}

String _mb(int bytes) => (bytes / 1e6).toStringAsFixed(2);

String _describe(DownloadEnd end) => switch (end) {
  DownloadComplete() => 'complete',
  DownloadCancelled() => 'cancelled',
  DownloadStopped(:final at, :final statusCode) => 'HTTP $statusCode at $at',
  DownloadFailed(:final at, :final error) => '$error at $at',
};
