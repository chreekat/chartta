import 'dart:convert';
import 'dart:io';

import 'package:chartta/map/fetch.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _from = Uri.parse('https://chart.example/v1/sheets/9/290/122.json');

void main() {
  test('a manifest names the archives, by paths on its own host; what the '
      'app does not know is ignored', () {
    final archives = archivesIn('''
      {
        "released": "2027-01-01",
        "map": {"path": "/v1/o/aa", "sha256": "aa", "size": 3, "zoom": 13},
        "contours": {"path": "/v1/o/cc", "sha256": "cc", "size": 4},
        "elevation": {"path": "/v1/o/bb", "sha256": "bb", "size": 5}
      }''', from: _from);
    expect(archives, (
      map: (
        url: Uri.parse('https://chart.example/v1/o/aa'),
        sha256: 'aa',
        size: 3,
      ),
      contours: (
        url: Uri.parse('https://chart.example/v1/o/cc'),
        sha256: 'cc',
        size: 4,
      ),
      elevation: (
        url: Uri.parse('https://chart.example/v1/o/bb'),
        sha256: 'bb',
        size: 5,
      ),
    ));
  });

  test('a sheet may have no contours and no elevations', () {
    final archives = archivesIn(
      '{"map": {"path": "/a", "sha256": "a", "size": 1}}',
      from: _from,
    );
    expect(archives.contours, isNull);
    expect(archives.elevation, isNull);
  });

  for (final (what, manifest) in [
    ('not JSON', '<html>'),
    (
      'without a map',
      '{"elevation": {"path": "/a", "sha256": "a", "size": 1}}',
    ),
    (
      'with an archive missing its size',
      '{"map": {"path": "/a", "sha256": "a"}}',
    ),
  ]) {
    test('a manifest $what is not understood', () {
      expect(
        () => archivesIn(manifest, from: _from),
        throwsA(FetchFailure.notUnderstood),
      );
    });
  }

  group('from a service on this machine', () {
    final bytes = List.generate(200000, (i) => i % 251);
    late Directory dir;
    late HttpServer server;
    late HttpClient client;

    /// Answers a request for the archive, `from` byte on.
    late Future<void> Function(HttpRequest request, int from) answer;
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('fetch');
      client = fetchClient();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (request.uri.path == '/manifest') {
          request.response.write(
            jsonEncode({
              'map': {
                'path': '/map',
                'sha256': '${sha256.convert(bytes)}',
                'size': bytes.length,
              },
            }),
          );
          return request.response.close();
        }
        final range = request.headers.value(HttpHeaders.rangeHeader);
        await answer(
          request,
          int.parse(RegExp('[0-9]+').stringMatch(range ?? '0')!),
        );
      });
    });
    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
      dir.deleteSync(recursive: true);
    });

    Future<void> fetch() => fetchArchive(
      client,
      Uri.parse('http://localhost:${server.port}/manifest'),
      Archive.map,
      key: 'key',
      dir: dir.path,
    );
    File file() => File(p.join(dir.path, Archive.map.fileName));

    /// Sends the archive's bytes [from] up to [to], then hangs up.
    Future<void> cutShort(HttpRequest request, int from, int to) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      final status = from == 0 ? '200 OK' : '206 Partial Content';
      socket.write(
        'HTTP/1.1 $status\r\nContent-Length: ${bytes.length - from}\r\n\r\n',
      );
      socket.add(bytes.sublist(from, to));
      await socket.flush();
      await socket.close();
      socket.destroy();
    }

    test('a connection lost halfway loses nothing: what came is kept, and the '
        'next fetch asks for the rest', () async {
      final asked = <int>[];
      answer = (request, from) {
        asked.add(from);
        return cutShort(request, from, from == 0 ? 120000 : bytes.length);
      };
      await expectLater(fetch(), throwsA(FetchFailure.interrupted));
      expect(file().existsSync(), isFalse);
      await fetch();
      expect(asked, [0, 120000]);
      expect(file().readAsBytesSync(), bytes);
    });

    test('a connection lost before anything came is no answer', () async {
      answer = (request, from) => cutShort(request, from, from);
      await expectLater(fetch(), throwsA(FetchFailure.noAnswer));
    });

    test('only a 404 says there is no such archive; a service in trouble gives '
        'no answer', () async {
      for (final (status, failure) in [
        (404, FetchFailure.notServed),
        (503, FetchFailure.noAnswer),
      ]) {
        answer = (request, _) {
          request.response.statusCode = status;
          return request.response.close();
        };
        await expectLater(fetch(), throwsA(failure));
      }
    });

    test('closing the client by force ends a fetch that is waiting', () async {
      answer = (request, _) async => client.close(force: true);
      await expectLater(fetch(), throwsA(isA<FetchFailure>()));
    });
  });
}
