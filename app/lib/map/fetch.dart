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

/// The archives of a sheet: the map, and the contours and the elevations where
/// it has them.
typedef Archives = ({
  ServedArchive map,
  ServedArchive? contours,
  ServedArchive? elevation,
});

/// Which of a sheet's archives, the most needed first, and the name of the file
/// the app keeps it in.
enum Archive {
  map('map.pmtiles'),
  contours('contours.pmtiles'),
  elevation('elevation.pmtiles');

  const Archive(this.fileName);

  final String fileName;
}

/// Why an archive did not come.
enum FetchFailure implements Exception {
  keyRefused,
  notServed,
  noAnswer,

  /// Some more of it came before the connection was lost.
  interrupted,
  notUnderstood,
  damaged,
  notWritten,
}

/// The archives that the manifest fetched from [from] names, their paths
/// resolved against it. Throws [FetchFailure.notUnderstood] where it lacks
/// something the app needs; what the app does not know is ignored.
Archives archivesIn(String manifest, {required Uri from}) {
  ServedArchive archive(Object? json) => switch (json) {
    {
      'path': final String path,
      'sha256': final String sha256,
      'size': final int size,
    } =>
      (url: from.resolve(path), sha256: sha256, size: size),
    _ => throw FetchFailure.notUnderstood,
  };
  ServedArchive? optional(Object? json) => json == null ? null : archive(json);
  final Object? json;
  try {
    json = jsonDecode(manifest);
  } on FormatException {
    throw FetchFailure.notUnderstood;
  }
  return switch (json) {
    {'map': final map} => (
      map: archive(map),
      contours: optional(json['contours']),
      elevation: optional(json['elevation']),
    ),
    _ => throw FetchFailure.notUnderstood,
  };
}

/// How long the service may stay silent.
const _patience = Duration(seconds: 30);

/// A client for [fetchArchive]. Closing it by force abandons the fetch.
HttpClient fetchClient() => HttpClient()..connectionTimeout = _patience;

/// Fetches, over [client], the [wanted] archive that the manifest at
/// [manifest] names into [dir], showing [key]. It appears under its file name
/// only once whole, and [onGain] is told whenever more of it comes, and how much of
/// the whole is here. Throws a [FetchFailure]; fetching again then takes up
/// where this left off.
Future<void> fetchArchive(
  HttpClient client,
  Uri manifest,
  Archive wanted, {
  required String key,
  required String dir,
  void Function(double fraction)? onGain,
}) async {
  var gained = false;
  try {
    final response = await _get(client, manifest, key: key);
    final archives = archivesIn(
      await utf8.decodeStream(response.timeout(_patience)),
      from: manifest,
    );
    final archive = switch (wanted) {
      Archive.map => archives.map,
      Archive.contours => archives.contours,
      Archive.elevation => archives.elevation,
    };
    if (archive == null) throw FetchFailure.notServed;
    Directory(dir).createSync(recursive: true);
    // Named by hash, so that a part is only ever added to by its own archive.
    final part = File(p.join(dir, '${archive.sha256}.part'));
    await _fetch(
      client,
      archive,
      part,
      key: key,
      onGain: (fraction) {
        gained = true;
        onGain?.call(fraction);
      },
    );
    await part.rename(p.join(dir, wanted.fileName));
  } on FileSystemException {
    throw FetchFailure.notWritten;
  } on IOException {
    throw gained ? FetchFailure.interrupted : FetchFailure.noAnswer;
  } on TimeoutException {
    throw gained ? FetchFailure.interrupted : FetchFailure.noAnswer;
  } on FormatException {
    throw FetchFailure.notUnderstood;
    // What a client closed by force throws when asked for more.
    // ignore: avoid_catching_errors
  } on StateError {
    throw FetchFailure.noAnswer;
  }
}

/// Fetches what [part] lacks of [archive], telling [onGain] as it comes, and
/// checks the whole.
Future<void> _fetch(
  HttpClient client,
  ServedArchive archive,
  File part, {
  required String key,
  required void Function(double fraction) onGain,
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
        bytes += chunk.length;
        onGain(bytes / archive.size);
      }
    } finally {
      await file.close();
    }
    if (bytes < archive.size) throw const HttpException('cut short');
  }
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
    HttpStatus.notFound => throw FetchFailure.notServed,
    _ => throw FetchFailure.noAnswer,
  };
}
