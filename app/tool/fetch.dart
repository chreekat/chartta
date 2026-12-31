/// Fetches what a phone lacks of a sheet, or has older, as the app does when
/// started on an unmetered network:
/// `dart run tool/fetch.dart <service URL> <key> <directory> <zoom>/<column>/<row>`,
/// the directory being where the phone keeps its sheets.
library;

import 'dart:io';

import 'package:chartta/map/fetch.dart';
import 'package:chartta/map/sheets.dart';

Future<void> main(List<String> args) async {
  final [service, key, dir, path] = args;
  final [zoom, column, row] = [
    for (final part in path.split('/')) int.parse(part),
  ];
  final sheet = (zoom: zoom, column: column, row: row);
  final sheets = Sheets(
    dir: dir,
    ask: (client, sheet) => fetchManifest(
      client,
      Uri.parse('$service/v1/sheets/${sheetPath(sheet)}.json'),
      key: key,
    ),
    fetch: (client, archive, served, dir, {required onGain}) => fetchArchive(
      client,
      archive,
      served,
      key: key,
      dir: dir,
      onGain: onGain,
    ),
    onChange: () {},
  );
  await sheets.open();
  sheets.want({sheet}, network: Network.unmetered);
  await sheets.settled;
  if (sheets.trouble(sheet) case final trouble?) {
    stderr.writeln(trouble.name);
    exitCode = 1;
  }
}
