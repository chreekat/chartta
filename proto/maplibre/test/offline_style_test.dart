import 'dart:convert';
import 'dart:io';

import 'package:chartta_tb_maplibre/offline_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const online = {
    'version': 8,
    'sources': {
      'taustakartta': {
        'type': 'vector',
        'url': 'https://example.test/tilejson.json',
      },
    },
    'glyphs': 'https://example.test/glyphs/{fontstack}/{range}.pbf',
    'layers': [
      {'id': 'bg', 'type': 'background'},
    ],
  };

  test(
    'vector sources point at the MBTiles file and glyphs at the directory',
    () {
      final result = jsonDecode(
        offlineStyle(
          jsonEncode(online),
          mbtilesPath: '/data/area/pallas.mbtiles',
          glyphsDir: '/data/area/glyphs',
        ),
      ) as Map<String, Object?>;
      final source =
          (result['sources'] as Map)['taustakartta'] as Map<String, Object?>;
      expect(source['url'], 'mbtiles:///data/area/pallas.mbtiles');
      expect(
        result['glyphs'],
        'file:///data/area/glyphs/{fontstack}/{range}.pbf',
      );
      expect(result['layers'], online['layers']);
    },
  );

  test('no https URL survives', () {
    final result = offlineStyle(
      jsonEncode(online),
      mbtilesPath: '/a/b.mbtiles',
      glyphsDir: '/a/glyphs',
    );
    expect(result, isNot(contains('https://')));
  });

  test('the checked-in MML style has no key and one vector source', () async {
    // flutter test runs with the project as cwd.
    final text = await File('assets/mml/backgroundmap.json').readAsString();
    expect(text, isNot(contains('api-key')));
    final style = jsonDecode(text) as Map<String, Object?>;
    expect((style['sources'] as Map).keys, ['taustakartta']);
    expect(style.containsKey('sprite'), isFalse);
  });
}
