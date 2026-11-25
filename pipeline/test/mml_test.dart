import 'package:pipeline/mml.dart';
import 'package:pipeline/tiles.dart';
import 'package:test/test.dart';

void main() {
  test('a tile URL has the row before the column, as WMTS REST does', () {
    expect(
      tileUrl(const Tile(10, 580, 234)).toString(),
      'https://avoin-karttakuva.maanmittauslaitos.fi/avoin/wmts/1.0.0/'
      'maastokartta/default/WGS84_Pseudo-Mercator/10/234/580.png',
    );
  });

  test('the key becomes a basic-auth user name with an empty password', () {
    expect(authHeaders('abc'), {'Authorization': 'Basic YWJjOg=='});
  });

  test('the key file is trimmed and must not be empty', () {
    expect(parseKey(' k \n'), 'k');
    expect(() => parseKey(' \n'), throwsFormatException);
  });
}
