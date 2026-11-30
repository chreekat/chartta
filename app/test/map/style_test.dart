import 'dart:convert';

import 'package:chartta/map/style.dart';
import 'package:test/test.dart';

void main() {
  test('the style draws one local PMTiles archive as one raster layer', () {
    final style = jsonDecode(
      maastokarttaStyle(archivePath: '/data/pallas.pmtiles', brightness: 1),
    ) as Map<String, Object?>;
    final sources = style['sources'] as Map<String, Object?>;
    final source = sources.values.single as Map<String, Object?>;
    expect(source['type'], 'raster');
    expect(source['url'], 'pmtiles://file:///data/pallas.pmtiles');
    expect(source['attribution'], '© Maanmittauslaitos');
    final layer = (style['layers'] as List).single as Map<String, Object?>;
    expect(layer['type'], 'raster');
    expect(layer['source'], sources.keys.single);
    expect(
      maastokarttaStyle(archivePath: '/x', brightness: 1),
      isNot(contains('http')),
    );
  });
}
