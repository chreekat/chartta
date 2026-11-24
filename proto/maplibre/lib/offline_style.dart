import 'dart:convert';

/// The style with every vector source read from [mbtilesPath] and glyphs
/// from `<glyphsDir>/<fontstack>/<range>.pbf`; no URL left needs a network.
String offlineStyle(
  String styleJson, {
  required String mbtilesPath,
  required String glyphsDir,
}) {
  final style = jsonDecode(styleJson) as Map<String, Object?>;
  final sources = style['sources'] as Map<String, Object?>;
  for (final source in sources.values.cast<Map<String, Object?>>()) {
    if (source['type'] == 'vector') {
      source.remove('tiles');
      source['url'] = 'mbtiles://$mbtilesPath';
    }
  }
  style['glyphs'] = 'file://$glyphsDir/{fontstack}/{range}.pbf';
  style.remove('sprite');
  return jsonEncode(style);
}
