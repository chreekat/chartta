import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;
import 'package:mml_crawl/crawl.dart';
import 'package:mml_crawl/fonts.dart';
import 'package:mml_crawl/mbtiles.dart';
import 'package:mml_crawl/mml.dart';
import 'package:mml_crawl/tiles.dart';
import 'package:path/path.dart' as p;

/// Pallas-Yllästunturi national park plus Olos.
const defaultBBox = '23.55,67.50,24.65,68.45';

/// Latin-1 plus Latin Extended A/B cover Finnish, Swedish and Sámi names.
const defaultGlyphRanges = '0-255,256-511,512-767,768-1023';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('out', help: 'Output directory', mandatory: true)
    ..addOption(
      'key-file',
      help: 'File holding the MML API key',
      mandatory: true,
    )
    ..addOption(
      'style',
      help: 'MML style JSON whose fonts to fetch glyphs for',
      defaultsTo: p.join(
        p.dirname(Platform.script.toFilePath()),
        '..',
        '..',
        'assets',
        'mml',
        'backgroundmap.json',
      ),
    )
    ..addOption(
      'name',
      help: 'Base name of the MBTiles file',
      defaultsTo: 'pallas',
    )
    ..addOption('bbox', help: 'west,south,east,north', defaultsTo: defaultBBox)
    ..addOption(
      'zoom',
      help: 'Inclusive range, clamped to the source maxzoom',
      defaultsTo: '8-15',
    )
    ..addOption('concurrency', defaultsTo: '4')
    ..addOption('glyph-ranges', defaultsTo: defaultGlyphRanges)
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
    return Fetched(response.statusCode, response.bodyBytes);
  }

  final outDir = Directory(args.option('out')!)..createSync(recursive: true);
  final bboxValues = args.option('bbox')!.split(',').map(double.parse).toList();
  final bbox = BBox(
    west: bboxValues[0],
    south: bboxValues[1],
    east: bboxValues[2],
    north: bboxValues[3],
  );
  final concurrency = int.parse(args.option('concurrency')!);

  final tileJson = await _tileJson(fetch);
  final sourceMaxZoom = tileJson['maxzoom'] as int;
  final zooms = parseZoomRange(args.option('zoom')!)
      .where((z) => z <= sourceMaxZoom)
      .toList();
  stdout.writeln('source maxzoom $sourceMaxZoom; crawling zooms $zooms');

  final mbtilesPath = p.join(outDir.path, '${args.option('name')}.mbtiles');
  final resume = args.flag('resume');
  final db = resume ? Mbtiles.open(mbtilesPath) : Mbtiles.create(mbtilesPath);
  db.setMetadata({
    'name': tileJson['name'] as String,
    'format': 'pbf',
    'type': 'baselayer',
    'version': tileJson['version'] as String,
    'description':
        'Maanmittauslaitos taustakartta vector tiles, crawled for $defaultBBox',
    'attribution': '© Maanmittauslaitos',
    'bounds': bbox.toMetadata(),
    'center':
        '${(bbox.west + bbox.east) / 2},${(bbox.south + bbox.north) / 2},${zooms.first}',
    'minzoom': '${zooms.first}',
    'maxzoom': '${zooms.last}',
    'json': jsonEncode({'vector_layers': tileJson['vector_layers']}),
  });

  final rows = <List<String>>[];
  final total = Stopwatch()..start();
  var stopped = false;
  for (final zoom in zooms) {
    final tiles = tilesCovering(bbox, zoom: zoom).toList();
    final todo = resume ? tiles.where((t) => !db.hasTile(t)).toList() : tiles;
    var compressed = 0;
    stdout.write('z$zoom: ${tiles.length} tiles, ${todo.length} to fetch ');
    final watch = Stopwatch()..start();
    final report = await db.transaction(
      () => crawl(
        [
          for (final tile in todo)
            Job(tileUrl(tile), (body) {
              final gz = Uint8List.fromList(gzip.encode(body));
              compressed += gz.length;
              db.putTile(tile, gz);
            }),
        ],
        fetch: fetch,
        maxConcurrent: concurrency,
        onProgress: (r) {
          if ((r.fetched + r.missing) % 200 == 0) stdout.write('.');
        },
      ),
    );
    watch.stop();
    stdout.writeln(' done in ${_s(watch.elapsed)}');
    rows.add([
      '$zoom',
      '${tiles.length}',
      '${report.fetched}',
      '${report.missing}',
      _kb(report.bytes),
      _kb(compressed),
      _s(watch.elapsed),
      _ms(report.durations),
    ]);
    if (report.stoppedBy case final stop?) {
      stderr.writeln('STOPPED: HTTP ${stop.status} for ${stop.url}');
      stopped = true;
      break;
    }
  }
  final tileCount = db.tileCount();
  db.close();

  stdout.writeln();
  stdout.writeln(
    '| zoom | tiles | fetched | missing | raw | gzip | wall | response ms (median / p95 / max) |',
  );
  stdout.writeln('|---|---|---|---|---|---|---|---|');
  for (final row in rows) {
    stdout.writeln('| ${row.join(' | ')} |');
  }
  stdout.writeln();
  stdout.writeln(
    'MBTiles: $mbtilesPath, $tileCount tiles, '
    '${_kb(File(mbtilesPath).lengthSync())} on disk, total wall ${_s(total.elapsed)}',
  );
  if (stopped) {
    client.close();
    exit(2);
  }

  final glyphsDir = Directory(p.join(outDir.path, 'glyphs'));
  final stacks = fontStacksInStyle(
    File(args.option('style')!).readAsStringSync(),
  );
  final ranges = args.option('glyph-ranges')!.split(',');
  stdout.writeln(
    'glyphs: ${stacks.length} font stacks x ${ranges.length} ranges',
  );
  final glyphWatch = Stopwatch()..start();
  final glyphReport = await crawl(
    [
      for (final stack in stacks)
        for (final range in ranges)
          Job(glyphUrl(stack, range), (body) {
            File(p.join(glyphsDir.path, stack, '$range.pbf'))
              ..parent.createSync(recursive: true)
              ..writeAsBytesSync(body);
          }),
    ],
    fetch: fetch,
    maxConcurrent: concurrency,
  );
  stdout.writeln(
    'glyphs: ${glyphReport.fetched} files, ${_kb(glyphReport.bytes)}, '
    '${glyphReport.missing} missing, ${_s(glyphWatch.elapsed)}, '
    'response ms ${_ms(glyphReport.durations)}',
  );
  if (glyphReport.stoppedBy case final stop?) {
    stderr.writeln('STOPPED: HTTP ${stop.status} for ${stop.url}');
    client.close();
    exit(2);
  }
  client.close();
}

Future<Map<String, Object?>> _tileJson(Fetch fetch) async {
  final result = await fetch(tileJsonUrl());
  if (result.status != 200) {
    stderr.writeln('tilejson: HTTP ${result.status}');
    exit(1);
  }
  return jsonDecode(utf8.decode(result.body)) as Map<String, Object?>;
}

String _kb(int bytes) => '${(bytes / 1024).toStringAsFixed(0)} KB';

String _s(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

String _ms(List<Duration> durations) {
  if (durations.isEmpty) return '-';
  final sorted = durations.map((d) => d.inMilliseconds).toList()..sort();
  int at(double q) => sorted[((sorted.length - 1) * q).round()];
  return '${at(0.5)} / ${at(0.95)} / ${sorted.last}';
}
