/// Fetching the map's archives from chart.chartta.fi. No Flutter.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path/path.dart' as p;

import '../credits/credits.dart';

/// An archive as the service names it: where it is, the SHA-256 of its
/// bytes in hex, how many they are, and whose its data is.
typedef ServedArchive = ({
  Uri url,
  String sha256,
  int size,
  List<Attribution> credits,
});

/// The kinds of archive a sheet has, the most needed first, by their names in
/// its manifest. Only the map is always there.
enum Archive { map, contours, elevation }

/// What the service has of a sheet.
typedef Archives = Map<Archive, ServedArchive>;

/// The file under a sheet's directory that its [archive] of hash [sha256] is
/// kept in. A newer one has another name: MapLibre remembers what an archive
/// at a path held.
String archiveFile(Archive archive, String sha256) =>
    '${archive.name}-$sha256.pmtiles';

/// The file beside it that says whose its data is.
String creditsFile(Archive archive, String sha256) =>
    '${archive.name}-$sha256.json';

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
      (
        url: from.resolve(path),
        sha256: sha256,
        size: size,
        credits: attributionsIn(json['credits']),
      ),
    _ => throw FetchFailure.notUnderstood,
  };
  final Object? json;
  try {
    json = jsonDecode(manifest);
  } on FormatException {
    throw FetchFailure.notUnderstood;
  }
  return switch (json) {
    {'map': _} => {
      for (final kind in Archive.values)
        if (json[kind.name] case final named?) kind: archive(named),
    },
    _ => throw FetchFailure.notUnderstood,
  };
}

/// How long the service may stay silent.
const _patience = Duration(seconds: 30);

/// A client for [fetchManifest] and [fetchArchive]. Closing it by force
/// abandons the fetch.
HttpClient fetchClient() => HttpClient()..connectionTimeout = _patience;

/// Asks, over [client], what the service has of the sheet whose manifest is at
/// [manifest], showing [key]. Throws a [FetchFailure].
Future<Archives> fetchManifest(
  HttpClient client,
  Uri manifest, {
  required String key,
}) => _failing(() async {
  final response = await _get(client, manifest, key: key);
  return archivesIn(
    await utf8.decodeStream(response.timeout(_patience)),
    from: manifest,
  );
}, onLost: () => FetchFailure.noAnswer);

/// Fetches, over [client], the [served] archive, a sheet's [archive], into
/// [dir], showing [key]. It appears as its [archiveFile] only once whole, its
/// [creditsFile] before it, and [onGain] is told whenever more of it comes, and
/// how much of the whole is here. Throws a [FetchFailure]; fetching again then
/// takes up where this left off.
Future<void> fetchArchive(
  HttpClient client,
  Archive archive,
  ServedArchive served, {
  required String key,
  required String dir,
  void Function(double fraction)? onGain,
}) {
  var gained = false;
  return _failing(() async {
    Directory(dir).createSync(recursive: true);
    // Named by hash, so that a part is only ever added to by its own archive.
    final part = File(p.join(dir, '${served.sha256}.part'));
    await _fetch(
      client,
      served,
      part,
      key: key,
      onGain: (fraction) {
        gained = true;
        onGain?.call(fraction);
      },
    );
    keepCredits(archive, served, dir: dir);
    await part.rename(p.join(dir, archiveFile(archive, served.sha256)));
  }, onLost: () => gained ? FetchFailure.interrupted : FetchFailure.noAnswer);
}

/// Writes whose the data of [served], a sheet's [archive] kept in [dir], is.
void keepCredits(
  Archive archive,
  ServedArchive served, {
  required String dir,
}) =>
    File(p.join(dir, creditsFile(archive, served.sha256)))
        .writeAsStringSync(attributionsJson(served.credits));

/// Whose the data of the [archive] of hash [sha256] kept in [dir] is; nobody's
/// where the file that says so is missing or cut short.
List<Attribution> creditsKept(
  Archive archive,
  String sha256, {
  required String dir,
}) {
  final file = File(p.join(dir, creditsFile(archive, sha256)));
  if (!file.existsSync()) return const [];
  try {
    return attributionsIn(jsonDecode(file.readAsStringSync()));
  } on FormatException {
    return const [];
  }
}

/// What [fetch] gives, whatever it throws made a [FetchFailure]: [onLost]'s for
/// a connection lost.
Future<T> _failing<T>(
  Future<T> Function() fetch, {
  required FetchFailure Function() onLost,
}) async {
  try {
    return await fetch();
  } on FileSystemException {
    throw FetchFailure.notWritten;
  } on IOException {
    throw onLost();
  } on TimeoutException {
    throw onLost();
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
  if (await sha256Of(part.path) != archive.sha256) {
    await part.delete();
    throw FetchFailure.damaged;
  }
}

/// The SHA-256 of the file at [path], in hex.
Future<String> sha256Of(String path) => Isolate.run(
  () async => '${await sha256.bind(File(path).openRead()).first}',
);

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
