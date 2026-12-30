/// Fetching the map's archives from chart.chartta.fi. No Flutter.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path/path.dart' as p;

/// An archive as the service names it: where it is, the SHA-256 of its
/// bytes in hex, and how many they are.
typedef ServedArchive = ({Uri url, String sha256, int size});

/// The archives the app draws and reads from.
typedef Archives<T> = ({T map, T elevation});

/// The names of the files the app keeps its archives in.
const Archives<String> archiveNames = (
  map: 'map.pmtiles',
  elevation: 'elevation.pmtiles',
);

/// Why the archives did not come.
enum FetchFailure implements Exception {
  keyRefused,
  notServed,
  noAnswer,
  notUnderstood,
  damaged,
  notWritten,
}

/// [failure] as the display writes it.
String failureText(FetchFailure failure) => switch (failure) {
  FetchFailure.keyRefused => 'KEY REFUSED',
  FetchFailure.notServed => 'MAP NOT SERVED',
  FetchFailure.noAnswer => 'NO ANSWER',
  FetchFailure.notUnderstood => 'ANSWER NOT UNDERSTOOD',
  FetchFailure.damaged => 'MAP DAMAGED IN TRANSIT',
  FetchFailure.notWritten => 'MAP NOT WRITTEN',
};

/// The archives that the manifest fetched from [from] names, their paths
/// resolved against it. Throws [FetchFailure.notUnderstood] where it lacks
/// something the app needs; what the app does not know is ignored.
Archives<ServedArchive> archivesIn(String manifest, {required Uri from}) {
  ServedArchive archive(Object? json) => switch (json) {
    {
      'path': final String path,
      'sha256': final String sha256,
      'size': final int size,
    } =>
      (url: from.resolve(path), sha256: sha256, size: size),
    _ => throw FetchFailure.notUnderstood,
  };
  final Object? json;
  try {
    json = jsonDecode(manifest);
  } on FormatException {
    throw FetchFailure.notUnderstood;
  }
  return switch (json) {
    {'map': final map, 'elevation': final elevation} => (
      map: archive(map),
      elevation: archive(elevation),
    ),
    _ => throw FetchFailure.notUnderstood,
  };
}

/// How long the service may stay silent.
const _patience = Duration(seconds: 30);

/// Fetches the archives that the manifest at [manifest] names into [dir],
/// showing [key], and tells [onProgress] how much of them is there. The
/// archives appear under their [archiveNames] only once both are whole.
/// Throws a [FetchFailure]; fetching again then takes up where this left
/// off.
Future<void> fetchArchives(
  Uri manifest, {
  required String key,
  required String dir,
  required void Function(int bytes, int of) onProgress,
}) async {
  final client = HttpClient()..connectionTimeout = _patience;
  try {
    final response = await _get(client, manifest, key: key);
    final archives = archivesIn(
      await utf8.decodeStream(response.timeout(_patience)),
      from: manifest,
    );
    final (:map, :elevation) = archives;
    // Named by hash, so that a part is only ever added to by its own archive.
    final parts = (
      map: File(p.join(dir, '${map.sha256}.part')),
      elevation: File(p.join(dir, '${elevation.sha256}.part')),
    );
    final of = map.size + elevation.size;
    await _fetch(client, elevation, parts.elevation, key: key, (bytes) {
      onProgress(bytes, of);
    });
    await _fetch(client, map, parts.map, key: key, (bytes) {
      onProgress(elevation.size + bytes, of);
    });
    // The map last: the app takes its presence to mean there is nothing to
    // fetch.
    await parts.elevation.rename(p.join(dir, archiveNames.elevation));
    await parts.map.rename(p.join(dir, archiveNames.map));
  } on FileSystemException {
    throw FetchFailure.notWritten;
  } on IOException {
    throw FetchFailure.noAnswer;
  } on TimeoutException {
    throw FetchFailure.noAnswer;
  } on FormatException {
    throw FetchFailure.notUnderstood;
  } finally {
    client.close(force: true);
  }
}

/// Fetches what [part] lacks of [archive], and checks the whole.
Future<void> _fetch(
  HttpClient client,
  ServedArchive archive,
  File part,
  void Function(int bytes) onProgress, {
  required String key,
}) async {
  var bytes = part.existsSync() ? part.lengthSync() : 0;
  if (bytes < archive.size) {
    final response = await _get(client, archive.url, key: key, from: bytes);
    if (response.statusCode == HttpStatus.ok) bytes = 0;
    final file = await part.open(
      mode: bytes == 0 ? FileMode.write : FileMode.append,
    );
    try {
      await for (final chunk in response.timeout(_patience)) {
        await file.writeFrom(chunk);
        onProgress(bytes += chunk.length);
      }
    } finally {
      await file.close();
    }
  }
  onProgress(bytes);
  final path = part.path;
  final hash = await Isolate.run(
    () async => '${await sha256.bind(File(path).openRead()).first}',
  );
  if (hash != archive.sha256) {
    await part.delete();
    throw FetchFailure.damaged;
  }
}

/// The answer to a request for [url] from byte [from] on, showing [key].
Future<HttpClientResponse> _get(
  HttpClient client,
  Uri url, {
  required String key,
  int from = 0,
}) async {
  final request = await client.getUrl(url);
  request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
  if (from > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-');
  final response = await request.close().timeout(_patience);
  return switch (response.statusCode) {
    HttpStatus.ok || HttpStatus.partialContent => response,
    HttpStatus.unauthorized => throw FetchFailure.keyRefused,
    _ => throw FetchFailure.notServed,
  };
}
