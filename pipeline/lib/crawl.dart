import 'dart:async';
import 'dart:typed_data';

/// One HTTP response, reduced to what the crawl decides on.
typedef Fetched = ({int status, Uint8List body});

typedef Fetch = Future<Fetched> Function(Uri url);

/// What the crawl does with a response.
enum Outcome {
  /// Store the body.
  store,

  /// Count the tile as missing and go on.
  missing,

  /// Stop the crawl: the server is refusing or failing.
  stop,

  /// A status the crawl has no answer for.
  unexpected,
}

/// The outcome of a response with HTTP [status].
Outcome outcomeOf(int status) => switch (status) {
  200 => Outcome.store,
  204 || 404 => Outcome.missing,
  429 => Outcome.stop,
  >= 500 && < 600 => Outcome.stop,
  _ => Outcome.unexpected,
};

/// A URL to fetch and what to do with a 200 body.
typedef Job = ({Uri url, void Function(Uint8List body) store});

/// The response that ended a crawl early.
typedef Stop = ({Uri url, int status});

class CrawlReport {
  int fetched = 0;
  int missing = 0;
  int bytes = 0;
  final List<Duration> durations = [];
  Stop? stoppedBy;
}

/// Runs [jobs] through [fetch] with at most [maxConcurrent] in flight,
/// acting on each response as [outcomeOf] says. A stop lets the requests
/// already in flight finish, starts no new one, and is named in the report.
Future<CrawlReport> crawl(
  Iterable<Job> jobs, {
  required Fetch fetch,
  required int maxConcurrent,
  void Function(CrawlReport progress)? onProgress,
}) async {
  final report = CrawlReport();
  final queue = jobs.iterator;

  Future<void> worker() async {
    while (report.stoppedBy == null && queue.moveNext()) {
      final job = queue.current;
      final watch = Stopwatch()..start();
      final result = await fetch(job.url);
      report.durations.add(watch.elapsed);
      switch (outcomeOf(result.status)) {
        case Outcome.store:
          job.store(result.body);
          report.fetched++;
          report.bytes += result.body.length;
        case Outcome.missing:
          report.missing++;
        case Outcome.stop:
          report.stoppedBy ??= (url: job.url, status: result.status);
        case Outcome.unexpected:
          throw StateError('unexpected HTTP ${result.status} for ${job.url}');
      }
      onProgress?.call(report);
    }
  }

  // moveNext is synchronous, so the workers never take the same job.
  await Future.wait([for (var i = 0; i < maxConcurrent; i++) worker()]);
  return report;
}
