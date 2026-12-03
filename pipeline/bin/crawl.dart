import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pipeline/crawl.dart';
import 'package:pipeline/mbtiles.dart';
import 'package:pipeline/mml.dart';
import 'package:pipeline/tiles.dart';

/// Pallas-Yllästunturi national park plus Olos.
const defaultBBox = '23.55,67.50,24.65,68.45';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Output directory', mandatory: true)
    ..addOption(
      'key-file',
      help: 'File holding the MML API key',
      mandatory: true,
    )
    ..addOption('name', help: 'Base name of the files', defaultsTo: 'pallas')
    ..addOption('bbox', help: 'west,south,east,north', defaultsTo: defaultBBox)
    ..addOption('zoom', help: 'Inclusive range', defaultsTo: '0-15')
    ..addOption('concurrency', defaultsTo: '4')
    ..addFlag(
      'resume',
      help: 'Add to an existing MBTiles file, skipping stored tiles',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final key = parseKey(File(args.option('key-file')!).readAsStringSync());
  final headers = authHeaders(key);
  final client = http.Client();
  Future<Fetched> fetch(Uri url) async {
    final response = await client.get(url, headers: headers);
    return (status: response.statusCode, body: response.bodyBytes);
  }

  final outDir = Directory(args.option('out')!)..createSync(recursive: true);
  final bboxValues = args.option('bbox')!.split(',').map(double.parse).toList();
  final BBox bbox = (
    west: bboxValues[0],
    south: bboxValues[1],
    east: bboxValues[2],
    north: bboxValues[3],
  );
  final concurrency = int.parse(args.option('concurrency')!);
  final zooms = parseZoomRange(args.option('zoom')!);

  final name = args.option('name')!;
  final mbtilesPath = p.join(outDir.path, '$name.mbtiles');
  final resume = args.flag('resume');
  final db = resume ? openMbtiles(mbtilesPath) : createMbtiles(mbtilesPath);
  setMetadata(db, {
    'name': 'maastokartta',
    'format': 'png',
    'type': 'baselayer',
    'version': '1',
    'description':
        'Maanmittauslaitos maastokartta, crawled for ${args.option('bbox')}',
    'attribution': '© Maanmittauslaitos',
    'bounds': boundsMetadata(bbox),
    'center':
        '${(bbox.west + bbox.east) / 2},${(bbox.south + bbox.north) / 2},${zooms.first}',
    'minzoom': '${zooms.first}',
    'maxzoom': '${zooms.last}',
  });

  final total = Stopwatch()..start();
  for (final zoom in zooms) {
    final tiles = tilesCovering(bbox, zoom: zoom).toList();
    final todo = resume ? tiles.where((t) => !hasTile(db, t)).toList() : tiles;
    stdout.write('z$zoom: ${tiles.length} tiles, ${todo.length} to fetch ');
    final watch = Stopwatch()..start();
    final report = await transaction(
      db,
      () => crawl(
        [
          for (final tile in todo)
            (url: tileUrl(tile), store: (body) => putTile(db, tile, body)),
        ],
        fetch: fetch,
        maxConcurrent: concurrency,
        onProgress: (r) {
          if ((r.fetched + r.missing) % 200 == 0) stdout.write('.');
        },
      ),
    );
    stdout.writeln(
      ' ${report.fetched} fetched, ${report.missing} missing, '
      '${_mb(report.bytes)}, ${_s(watch.elapsed)}',
    );
    if (report.stoppedBy case final stop?) {
      stderr.writeln('STOPPED: HTTP ${stop.status} for ${stop.url}');
      db.close();
      client.close();
      exit(2);
    }
  }
  final stored = tileCount(db);
  db.close();
  client.close();
  stdout.writeln(
    'MBTiles: $mbtilesPath, $stored tiles, '
    '${_mb(File(mbtilesPath).lengthSync())} on disk, ${_s(total.elapsed)}',
  );

  final pmtilesPath = p.join(outDir.path, '$name.pmtiles');
  final convert = await Process.run('pmtiles', [
    'convert',
    mbtilesPath,
    pmtilesPath,
  ]);
  if (convert.exitCode != 0) {
    stderr.writeln('pmtiles convert failed: ${convert.stderr}');
    exit(convert.exitCode);
  }
  stdout.writeln(
    'PMTiles: $pmtilesPath, ${_mb(File(pmtilesPath).lengthSync())}',
  );
}

String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

String _s(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
