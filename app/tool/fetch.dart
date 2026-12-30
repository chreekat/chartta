/// Fetches the map's archives as the app does, on this machine:
/// `dart run tool/fetch.dart <manifest URL> <key> <directory>`.
library;

import 'dart:io';

import 'package:chartta/map/fetch.dart';

Future<void> main(List<String> args) async {
  final [manifest, key, dir] = args;
  try {
    await fetchArchives(
      Uri.parse(manifest),
      key: key,
      dir: dir,
      onProgress: (bytes, of) => stdout.write('\r$bytes / $of'),
    );
    stdout.writeln();
  } on FetchFailure catch (failure) {
    stderr.writeln(failureText(failure));
    exitCode = 1;
  }
}
