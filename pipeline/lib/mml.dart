import 'dart:convert';

import 'tiles.dart';

/// MML's open map interface, tile matrix set WGS84_Pseudo-Mercator.
const mmlHost = 'avoin-karttakuva.maanmittauslaitos.fi';

/// The WMTS REST path of a raster `maastokartta` tile has TileRow before
/// TileCol.
Uri tileUrl(Tile tile) => Uri.https(
  mmlHost,
  '/avoin/wmts/1.0.0/maastokartta/default/WGS84_Pseudo-Mercator/'
  '${tile.zoom}/${tile.row}/${tile.column}.png',
);

/// The key is the user name of HTTP basic auth, with an empty password.
Map<String, String> authHeaders(String apiKey) => {
  'Authorization': 'Basic ${base64.encode(utf8.encode('$apiKey:'))}',
};

String parseKey(String fileContents) {
  final key = fileContents.trim();
  if (key.isEmpty) throw const FormatException('the key file is empty');
  return key;
}
