import 'dart:async';
import 'dart:typed_data';

import 'package:pipeline/crawl.dart';
import 'package:test/test.dart';

/// A fetcher that answers from a table and records how many run at once.
class FakeFetcher {
  FakeFetcher(this.responses);

  final Map<String, Fetched> responses;
  final List<String> requested = [];
  int inFlight = 0;
  int peakInFlight = 0;

  Future<Fetched> call(Uri url) async {
    requested.add(url.path);
    inFlight++;
    peakInFlight = peakInFlight > inFlight ? peakInFlight : inFlight;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    inFlight--;
    return responses[url.path] ?? (status: 404, body: Uint8List(0));
  }
}

Uri u(String path) => Uri.https('example.test', path);

void main() {
  test('every HTTP status has an outcome: store a 200, skip a 204 or 404, '
      'stop on a 429 or 5xx, anything else is unexpected', () {
    expect(outcomeOf(200), Outcome.store);
    expect(outcomeOf(204), Outcome.missing);
    expect(outcomeOf(404), Outcome.missing);
    expect(outcomeOf(429), Outcome.stop);
    for (final status in [500, 503, 599]) {
      expect(outcomeOf(status), Outcome.stop);
    }
    for (final status in [100, 201, 301, 304, 400, 401, 403, 418]) {
      expect(outcomeOf(status), Outcome.unexpected);
    }
  });

  test(
    'fetches every job, at most maxConcurrent at a time, and stores the bodies',
    () async {
      final fetcher = FakeFetcher({
        for (var i = 0; i < 10; i++)
          '/$i': (status: 200, body: Uint8List.fromList([i])),
      });
      final stored = <String, Uint8List>{};
      final report = await crawl(
        [
          for (var i = 0; i < 10; i++)
            (url: u('/$i'), store: (b) => stored['/$i'] = b),
        ],
        fetch: fetcher.call,
        maxConcurrent: 4,
      );
      expect(stored.length, 10);
      expect(stored['/7'], [7]);
      expect(fetcher.peakInFlight, lessThanOrEqualTo(4));
      expect(fetcher.peakInFlight, greaterThan(1));
      expect(report.fetched, 10);
      expect(report.bytes, 10);
      expect(report.stoppedBy, isNull);
    },
  );

  test('a 429 stops the crawl: no new requests start after it', () async {
    final fetcher = FakeFetcher({
      for (var i = 0; i < 20; i++) '/$i': (status: 200, body: Uint8List(1)),
      '/3': (status: 429, body: Uint8List(0)),
    });
    final report = await crawl(
      [for (var i = 0; i < 20; i++) (url: u('/$i'), store: (_) {})],
      fetch: fetcher.call,
      maxConcurrent: 2,
    );
    expect(report.stoppedBy?.status, 429);
    expect(report.stoppedBy?.url.path, '/3');
    // The one request already in flight beside it may finish; nothing else.
    expect(fetcher.requested.length, lessThanOrEqualTo(5));
    expect(report.fetched, lessThan(20));
  });

  test('a 5xx stops the crawl too, a 404 is counted and skipped', () async {
    final fetcher = FakeFetcher({
      '/a': (status: 200, body: Uint8List(1)),
      '/b': (status: 404, body: Uint8List(0)),
      '/c': (status: 503, body: Uint8List(0)),
    });
    final report = await crawl(
      [
        (url: u('/a'), store: (_) {}),
        (url: u('/b'), store: (_) {}),
        (url: u('/c'), store: (_) {}),
      ],
      fetch: fetcher.call,
      maxConcurrent: 1,
    );
    expect(report.fetched, 1);
    expect(report.missing, 1);
    expect(report.stoppedBy?.status, 503);
  });

  test('the report keeps every response time', () async {
    final fetcher = FakeFetcher({'/a': (status: 200, body: Uint8List(1))});
    final report = await crawl(
      [(url: u('/a'), store: (_) {})],
      fetch: fetcher.call,
      maxConcurrent: 1,
    );
    expect(report.durations, hasLength(1));
    expect(report.durations.single, greaterThan(Duration.zero));
  });
}
