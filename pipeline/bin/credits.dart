import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pipeline/credits.dart';
import 'package:pmtiles/pmtiles.dart';

/// Writes whose the data of each sheet's archives is into its directory, as
/// `credits.json`, telling the source of its map by the kind of its tiles:
/// `dart run bin/credits.dart <directory of the sheets>`.
Future<void> main(List<String> arguments) async {
  final [root] = arguments;
  for (final map in Directory(root).listSync(recursive: true)) {
    if (p.basename(map.path) != 'map.pmtiles') continue;
    final archive = await PmTilesArchive.from(map.path);
    final credits = creditsFor(archive.header.tileType);
    await archive.close();
    if (credits == null) {
      stderr.writeln('${map.path}: tiles of no source known');
      exit(1);
    }
    File(p.join(p.dirname(map.path), 'credits.json')).writeAsStringSync(
      jsonEncode({
        for (final MapEntry(key: kind, value: attributions) in credits.entries)
          kind: [
            for (final (:owner, :license, :url) in attributions)
              {'owner': owner, 'license': license, 'url': url},
          ],
      }),
    );
  }
}
