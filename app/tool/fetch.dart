/// Fetches a sheet's archives as the app does, on this machine:
/// `dart run tool/fetch.dart <manifest URL> <key> <directory>`.
library;

import 'dart:io';

import 'package:chartta/map/fetch.dart';

Future<void> main(List<String> args) async {
  final [manifest, key, dir] = args;
  final client = fetchClient();
  try {
    for (final archive in Archive.values) {
      await fetchArchive(
        client,
        Uri.parse(manifest),
        archive,
        key: key,
        dir: dir,
      );
    }
  } on FetchFailure catch (failure) {
    stderr.writeln(failure.name);
    exitCode = 1;
  } finally {
    client.close();
  }
}
