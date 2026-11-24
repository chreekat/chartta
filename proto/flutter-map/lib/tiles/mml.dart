import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'downloader.dart';
import 'tile_range.dart';

/// Thrown when the app or tool was started without an MML API key.
class MissingApiKey extends Error {
  @override
  String toString() =>
      'No MML API key. The app reads it from --dart-define=MML_API_KEY=...; '
      'tool/download.dart from --key-file. See README.md.';
}

/// A personal Maanmittauslaitos open-interface key; never logged or shown.
class MmlApiKey {
  MmlApiKey(this._key) {
    if (_key.isEmpty) throw MissingApiKey();
  }

  /// The key compiled in with `--dart-define=MML_API_KEY=...`, if any.
  factory MmlApiKey.fromEnvironment() =>
      MmlApiKey(const String.fromEnvironment('MML_API_KEY'));

  final String _key;

  /// HTTP basic auth: the key as the user name, empty password.
  String get authorizationHeader =>
      'Basic ${base64Encode(utf8.encode('$_key:'))}';

  @override
  String toString() => 'MmlApiKey(<redacted>)';
}

/// One MML WMTS layer in the WGS84_Pseudo-Mercator tile matrix set.
class MmlWmts {
  const MmlWmts(this.layer);

  static const maastokartta = MmlWmts('maastokartta');

  final String layer;

  /// MML's WMTS REST path has TileRow (y) before TileCol (x).
  Uri urlFor(TileId id) => Uri.https(
    'avoin-karttakuva.maanmittauslaitos.fi',
    '/avoin/wmts/1.0.0/$layer/default/WGS84_Pseudo-Mercator/'
        '${id.z}/${id.y}/${id.x}.png',
  );

  /// A [TileFetcher] for [Downloader] that reports anything but 200 as a
  /// refusal, so the run stops rather than storing error pages as tiles.
  /// A dropped connection is retried [retries] times, [retryDelay] apart.
  TileFetcher fetcher(
    http.Client client,
    MmlApiKey key, {
    int retries = 2,
    Duration retryDelay = const Duration(seconds: 1),
  }) => (id) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await client.get(
          urlFor(id),
          headers: {
            'Authorization': key.authorizationHeader,
            'User-Agent': 'chartta-tb-flutter-map',
          },
        );
        if (response.statusCode != 200) {
          return FetchRefused(response.statusCode);
        }
        return FetchedTile(Uint8List.fromList(response.bodyBytes));
      } on http.ClientException {
        if (attempt == retries) rethrow;
      } on SocketException {
        if (attempt == retries) rethrow;
      }
      await Future<void>.delayed(retryDelay);
    }
  };
}
