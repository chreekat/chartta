import 'dart:io';

import 'package:chartta_tb_flutter_map/tiles/downloader.dart';
import 'package:chartta_tb_flutter_map/tiles/mml.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const tile = TileId(z: 10, x: 580, y: 245);

void main() {
  test('the WMTS URL puts TileRow before TileCol', () {
    expect(
      MmlWmts.maastokartta
          .urlFor(const TileId(z: 10, x: 580, y: 245))
          .toString(),
      'https://avoin-karttakuva.maanmittauslaitos.fi/avoin/wmts/1.0.0/'
      'maastokartta/default/WGS84_Pseudo-Mercator/10/245/580.png',
    );
  });

  test('the key is sent as basic auth with an empty password', () {
    expect(MmlApiKey('abc').authorizationHeader, 'Basic YWJjOg==');
  });

  test('an empty key is refused loudly', () {
    expect(() => MmlApiKey(''), throwsA(isA<MissingApiKey>()));
  });

  group('fetcher', () {
    final key = MmlApiKey('abc');

    test('sends the key and returns the body of a 200', () async {
      late http.Request seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response.bytes([1, 2, 3], 200);
      });
      final outcome = await MmlWmts.maastokartta.fetcher(client, key)(tile);
      expect(seen.headers['Authorization'], 'Basic YWJjOg==');
      expect(seen.url.path, endsWith('/10/245/580.png'));
      expect((outcome as FetchedTile).bytes, [1, 2, 3]);
    });

    test('any non-200 status is a refusal, not a tile', () async {
      final client = MockClient((_) async => http.Response('busy', 429));
      final outcome = await MmlWmts.maastokartta.fetcher(client, key)(tile);
      expect((outcome as FetchRefused).statusCode, 429);
    });

    test('a dropped connection is retried before giving up', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        if (calls == 1) throw http.ClientException('connection closed');
        if (calls == 2) throw const SocketException('reset');
        return http.Response.bytes([7], 200);
      });
      final fetch = MmlWmts.maastokartta.fetcher(
        client,
        key,
        retryDelay: Duration.zero,
      );
      expect(((await fetch(tile)) as FetchedTile).bytes, [7]);
      expect(calls, 3);
    });

    test('a connection that keeps dropping surfaces the error', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('connection closed'),
      );
      final fetch = MmlWmts.maastokartta.fetcher(
        client,
        key,
        retryDelay: Duration.zero,
      );
      expect(fetch(tile), throwsA(isA<http.ClientException>()));
    });
  });
}
