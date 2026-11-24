import 'dart:async';
import 'dart:typed_data';

import 'tile_range.dart';
import 'tile_store.dart';

/// What one attempt to fetch a tile produced.
sealed class FetchOutcome {
  const FetchOutcome();
}

class FetchedTile extends FetchOutcome {
  const FetchedTile(this.bytes);
  final Uint8List bytes;
}

/// The server answered without a tile; the run must stop, not retry.
class FetchRefused extends FetchOutcome {
  const FetchRefused(this.statusCode);
  final int statusCode;
}

typedef TileFetcher = Future<FetchOutcome> Function(TileId id);

/// Why a run ended.
sealed class DownloadEnd {
  const DownloadEnd();
}

class DownloadComplete extends DownloadEnd {
  const DownloadComplete();
}

class DownloadCancelled extends DownloadEnd {
  const DownloadCancelled();
}

class DownloadStopped extends DownloadEnd {
  const DownloadStopped({required this.at, required this.statusCode});
  final TileId at;
  final int statusCode;
}

class DownloadFailed extends DownloadEnd {
  const DownloadFailed({required this.at, required this.error});
  final TileId at;
  final Object error;
}

class DownloadProgress {
  const DownloadProgress({
    required this.done,
    required this.total,
    required this.bytes,
  });

  /// Tiles fetched or skipped so far.
  final int done;
  final int total;

  /// Payload bytes fetched so far.
  final int bytes;

  /// Whole percent of [total] done, 0 to 100.
  int get percent => total == 0 ? 100 : (100 * done / total).floor();
}

class DownloadReport {
  const DownloadReport({
    required this.end,
    required this.fetched,
    required this.skipped,
    required this.bytes,
    required this.wall,
    required this.latencies,
  });

  final DownloadEnd end;
  final int fetched;

  /// Tiles that were already in the store.
  final int skipped;
  final int bytes;
  final Duration wall;

  /// Server round-trip per fetched tile, in completion order.
  final List<Duration> latencies;
}

/// Fills a [TileStore] from a [TileFetcher], a few tiles at a time.
class Downloader {
  Downloader({required this.store, required this.fetch, this.concurrency = 4})
    : assert(concurrency >= 1);

  final TileStore store;
  final TileFetcher fetch;

  /// Upper bound on fetches in flight; MML is a shared public service.
  final int concurrency;

  /// Fetches every tile of [tiles] missing from the store. The first refusal,
  /// error, or completion of [cancel] ends the run; fetches already in flight
  /// are still stored.
  Future<DownloadReport> run(
    List<TileId> tiles, {
    void Function(DownloadProgress)? onProgress,
    Future<void>? cancel,
  }) async {
    final clock = Stopwatch()..start();
    final queue = tiles.iterator;
    final latencies = <Duration>[];
    var fetched = 0;
    var skipped = 0;
    var bytes = 0;
    DownloadEnd? end;
    cancel?.then((_) => end ??= const DownloadCancelled());

    void report() => onProgress?.call(
      DownloadProgress(
        done: fetched + skipped,
        total: tiles.length,
        bytes: bytes,
      ),
    );

    Future<void> worker() async {
      while (end == null && queue.moveNext()) {
        final id = queue.current;
        if (store.contains(id)) {
          skipped++;
          report();
          continue;
        }
        final started = clock.elapsed;
        final FetchOutcome outcome;
        try {
          outcome = await fetch(id);
        } catch (error) {
          end ??= DownloadFailed(at: id, error: error);
          return;
        }
        switch (outcome) {
          case FetchedTile(bytes: final tileBytes):
            latencies.add(clock.elapsed - started);
            store.write(id, tileBytes, fetchedAt: DateTime.now());
            fetched++;
            bytes += tileBytes.length;
            report();
          case FetchRefused(:final statusCode):
            end ??= DownloadStopped(at: id, statusCode: statusCode);
        }
      }
    }

    await Future.wait(List.generate(concurrency, (_) => worker()));
    clock.stop();
    return DownloadReport(
      end: end ?? const DownloadComplete(),
      fetched: fetched,
      skipped: skipped,
      bytes: bytes,
      wall: clock.elapsed,
      latencies: latencies,
    );
  }
}
