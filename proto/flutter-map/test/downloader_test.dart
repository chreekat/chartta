import 'dart:async';
import 'dart:typed_data';

import 'package:chartta_tb_flutter_map/tiles/downloader.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_store.dart';
import 'package:test/test.dart';

const area = BoundingBox(south: 67.50, west: 23.55, north: 68.45, east: 24.65);

Uint8List bytesFor(TileId id) =>
    Uint8List.fromList([id.z, id.x & 0xff, id.y & 0xff]);

void main() {
  late TileStore store;
  setUp(() => store = TileStore.inMemory());
  tearDown(() => store.close());

  test('every tile of the list ends up in the store', () async {
    final tiles = area.tilesAt(8).toList();
    final downloader = Downloader(
      store: store,
      fetch: (id) async => FetchedTile(bytesFor(id)),
    );
    final report = await downloader.run(tiles);
    expect(report.end, isA<DownloadComplete>());
    expect(report.fetched, 6);
    expect(store.tileCount(z: 8), 6);
    expect(store.read(tiles.last), bytesFor(tiles.last));
  });

  test('tiles already in the store are not fetched again', () async {
    final tiles = area.tilesAt(8).toList();
    store.write(tiles.first, bytesFor(tiles.first), fetchedAt: DateTime.now());
    final fetched = <TileId>[];
    final downloader = Downloader(
      store: store,
      fetch: (id) async {
        fetched.add(id);
        return FetchedTile(bytesFor(id));
      },
    );
    final report = await downloader.run(tiles);
    expect(fetched, isNot(contains(tiles.first)));
    expect(report.fetched, 5);
    expect(report.skipped, 1);
  });

  test('at most `concurrency` fetches are in flight', () async {
    final tiles = area.tilesAt(10).toList(); // 40 tiles
    var inFlight = 0;
    var peak = 0;
    final downloader = Downloader(
      store: store,
      concurrency: 4,
      fetch: (id) async {
        inFlight++;
        peak = peak > inFlight ? peak : inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        inFlight--;
        return FetchedTile(bytesFor(id));
      },
    );
    await downloader.run(tiles);
    expect(peak, 4);
    expect(store.tileCount(), 40);
  });

  test('a refusal stops the run and is reported with its status', () async {
    final tiles = area.tilesAt(10).toList();
    var calls = 0;
    final downloader = Downloader(
      store: store,
      concurrency: 1,
      fetch: (id) async {
        calls++;
        if (calls == 3) return const FetchRefused(429);
        return FetchedTile(bytesFor(id));
      },
    );
    final report = await downloader.run(tiles);
    expect(report.end, isA<DownloadStopped>());
    expect((report.end as DownloadStopped).statusCode, 429);
    expect((report.end as DownloadStopped).at, tiles[2]);
    expect(calls, 3);
    expect(store.tileCount(), 2);
  });

  test('a thrown fetch error stops the run and is reported', () async {
    final tiles = area.tilesAt(8).toList();
    final downloader = Downloader(
      store: store,
      concurrency: 1,
      fetch: (id) async => throw StateError('no network'),
    );
    final report = await downloader.run(tiles);
    expect(report.end, isA<DownloadFailed>());
    expect((report.end as DownloadFailed).error, isA<StateError>());
  });

  test('progress is reported up to the full count', () async {
    final tiles = area.tilesAt(8).toList();
    final seen = <int>[];
    final downloader = Downloader(
      store: store,
      fetch: (id) async => FetchedTile(bytesFor(id)),
    );
    await downloader.run(tiles, onProgress: (p) => seen.add(p.done));
    expect(seen.last, 6);
    expect(seen, orderedEquals(seen..sort()));
  });

  test('the report carries bytes and one latency per fetch', () async {
    final tiles = area.tilesAt(8).toList();
    final downloader = Downloader(
      store: store,
      fetch: (id) async => FetchedTile(bytesFor(id)),
    );
    final report = await downloader.run(tiles);
    expect(report.bytes, 6 * 3);
    expect(report.latencies.length, 6);
  });

  test('cancelling stops new fetches', () async {
    final tiles = area.tilesAt(10).toList();
    final cancel = Completer<void>();
    var calls = 0;
    final downloader = Downloader(
      store: store,
      concurrency: 1,
      fetch: (id) async {
        calls++;
        if (calls == 2) cancel.complete();
        return FetchedTile(bytesFor(id));
      },
    );
    final report = await downloader.run(tiles, cancel: cancel.future);
    expect(report.end, isA<DownloadCancelled>());
    expect(calls, lessThan(5));
  });

  test('progress percent is floored and survives an empty run', () {
    expect(const DownloadProgress(done: 1, total: 3, bytes: 0).percent, 33);
    expect(const DownloadProgress(done: 3, total: 3, bytes: 0).percent, 100);
    expect(const DownloadProgress(done: 0, total: 0, bytes: 0).percent, 100);
  });
}
