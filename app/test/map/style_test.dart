import 'dart:convert';

import 'package:chartta/map/style.dart';
import 'package:test/test.dart';

void main() {
  test('the maastokartta style draws one local PMTiles archive as one raster layer', () {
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

  group('the OpenStreetMap style', () {
    Map<String, Object?> style(double brightness) => jsonDecode(
      osmStyle(
        archivePath: '/data/map.pmtiles',
        glyphsDir: '/data/glyphs',
        brightness: brightness,
      ),
    ) as Map<String, Object?>;

    test('draws one local vector archive, labels from local glyphs, and '
        'reaches no network', () {
      final drawn = style(1);
      final source = (drawn['sources'] as Map).values.single as Map;
      expect(source['type'], 'vector');
      expect(source['url'], 'pmtiles://file:///data/map.pmtiles');
      expect(source['attribution'], '© OpenStreetMap');
      expect(drawn['glyphs'], 'file:///data/glyphs/{fontstack}/{range}.pbf');
      expect(jsonEncode(drawn), isNot(contains('http')));
    });

    test('draws every color at the brightness, black staying black', () {
      final layers = {
        for (final layer in style(0.5)['layers'] as List)
          (layer as Map)['id']: layer['paint'] as Map,
      };
      expect(layers['background']!['background-color'], '#000000');
      expect(layers['place']!['text-halo-color'], '#808080');
      expect(layers['earth']!['fill-color'], colorText(dimmed(0xf4f1e8, .5)));
    });
  });

  test('a dimmed color scales each channel, rounding', () {
    expect(dimmed(0xffffff, 0.5), 0x808080);
    expect(dimmed(0x204060, 0.5), 0x102030);
    expect(dimmed(0xc0392b, 1), 0xc0392b);
    expect(colorText(0x0a0b0c), '#0a0b0c');
  });
}
