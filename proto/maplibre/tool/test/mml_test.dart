import 'package:mml_crawl/mml.dart';
import 'package:mml_crawl/tiles.dart';
import 'package:test/test.dart';

void main() {
  test('tile URLs put the row before the column, as MML\'s WMTS does', () {
    expect(
      tileUrl(const Tile(14, 9288, 3920)).toString(),
      'https://avoin-karttakuva.maanmittauslaitos.fi/vectortiles/taustakartta/wmts/1.0.0/taustakartta/default/v20/WGS84_Pseudo-Mercator/14/3920/9288.pbf',
    );
  });

  test('glyph URLs percent-encode the font stack', () {
    expect(
      glyphUrl('Liberation Sans NLSFI Left', '0-255').toString(),
      'https://avoin-karttakuva.maanmittauslaitos.fi/vectortiles/glyphs/Liberation%20Sans%20NLSFI%20Left/0-255.pbf',
    );
  });

  test('the key goes in a basic-auth header with an empty password', () {
    expect(authHeaders('abc'), {'Authorization': 'Basic YWJjOg=='});
  });

  test('readKey trims whitespace and rejects an empty file', () {
    expect(
      parseKey(' 0123456789abcdef0123456789abcdef0123\n'),
      '0123456789abcdef0123456789abcdef0123',
    );
    expect(() => parseKey('  \n'), throwsFormatException);
  });
}
