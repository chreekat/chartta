import 'dart:convert';

import 'package:chartta/map/archive.dart';
import 'package:chartta/map/style.dart';
import 'package:test/test.dart';

void main() {
  test('a raster sheet is one layer, named for its source', () {
    expect(rasterLayer('9/290/122', brightness: 0.5), {
      'id': '9/290/122',
      'type': 'raster',
      'source': '9/290/122',
      'paint': {'raster-brightness-max': 0.5},
    });
  });

  test('a source names the zooms its archive has, so that the deepest is '
      'enlarged past them', () {
    for (final kind in MapKind.values) {
      final source = archiveSource('/data/map.pmtiles', (
        kind: kind,
        minZoom: 9,
        maxZoom: 15,
      ));
      expect(source['url'], 'pmtiles://file:///data/map.pmtiles');
      expect((source['minzoom'], source['maxzoom']), (9, 15));
    }
  });

  group('the style', () {
    final style = jsonDecode(emptyStyle(glyphsDir: '/data/glyphs')) as Map;

    test('has its labels from local glyphs, and reaches no network', () {
      expect(style['glyphs'], 'file:///data/glyphs/{fontstack}/{range}.pbf');
      expect(jsonEncode(style), isNot(contains('http')));
    });

    test('has a place for each grid of sheets, the finer over the coarser, on '
        'black', () {
      final layers = style['layers'] as List;
      expect(
        [for (final layer in layers) (layer as Map)['id']],
        ['background', topOfSheets(0), topOfSheets(6), topOfSheets(9)],
      );
      expect(
        ((layers.first as Map)['paint'] as Map)['background-color'],
        '#000000',
      );
    });
  });

  test('a vector sheet has every color at the brightness', () {
    final layers = {
      for (final layer in vectorLayers('0/0/0', brightness: 0.5))
        layer['id']: layer['paint']! as Map,
    };
    expect(layers['0/0/0/place']!['text-halo-color'], '#808080');
    expect(
      layers['0/0/0/earth']!['fill-color'],
      colorText(dimmed(0xf4f1e8, .5)),
    );
  });

  test('a sheet\'s contours dim with it, and go under the first of its layers '
      'that is not land', () {
    final lines = contourLayersOf('9/1/2/contours', brightness: 0.5);
    expect(
      (lines.first['paint']! as Map)['line-color'],
      colorText(dimmed(0xc09a78, .5)),
    );
    expect(lines.map((layer) => layer['source']).toSet(), {'9/1/2/contours'});
    final ids = [
      for (final layer in vectorLayers('9/1/2', brightness: 1)) layer['id'],
    ];
    expect(ids[ids.indexOf(aboveContours('9/1/2'))], '9/1/2/water');
  });

  test('a dimmed color scales each channel, rounding', () {
    expect(dimmed(0xffffff, 0.5), 0x808080);
    expect(dimmed(0x204060, 0.5), 0x102030);
    expect(dimmed(0xc0392b, 1), 0xc0392b);
    expect(colorText(0x0a0b0c), '#0a0b0c');
  });
}
