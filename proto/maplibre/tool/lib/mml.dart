import 'dart:convert';

import 'tiles.dart';

/// MML's open vector tile interface, tile matrix set WGS84_Pseudo-Mercator.
const mmlHost = 'avoin-karttakuva.maanmittauslaitos.fi';
const _vectorTiles = '/vectortiles';
const _product = 'taustakartta/default/v20/WGS84_Pseudo-Mercator';

Uri tileJsonUrl() => Uri.https(
  mmlHost,
  '$_vectorTiles/tilejson/taustakartta/1.0.0/$_product/tilejson.json',
);

/// The WMTS tile path is `{z}/{TileRow}/{TileCol}.pbf`.
Uri tileUrl(Tile tile) => Uri.https(
  mmlHost,
  '$_vectorTiles/taustakartta/wmts/1.0.0/$_product/'
  '${tile.zoom}/${tile.row}/${tile.column}.pbf',
);

Uri glyphUrl(String fontStack, String range) =>
    Uri.https(mmlHost, '$_vectorTiles/glyphs/$fontStack/$range.pbf');

/// The key is the user name of HTTP basic auth, with an empty password.
Map<String, String> authHeaders(String apiKey) => {
  'Authorization': 'Basic ${base64.encode(utf8.encode('$apiKey:'))}',
};

String parseKey(String fileContents) {
  final key = fileContents.trim();
  if (key.isEmpty) throw const FormatException('the key file is empty');
  return key;
}
