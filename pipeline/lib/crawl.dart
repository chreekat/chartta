import 'dart:async';
import 'dart:typed_data';

/// One HTTP response, reduced to what the crawl decides on.
class Fetched {
  const Fetched(this.status, this.body);

  final int status;
  final Uint8List body;
}

typedef Fetch = Future<Fetched> Function(Uri url);

/// A URL to fetch and what to do with a 200 body.
class Job {
  const Job(this.url, this.store);

  final Uri url;
  final void Function(Uint8List body) store;
}

/// The response that ended a crawl early.
class Stop {
  const Stop(this.url, this.status);

  final Uri url;
  final int status;
}

class CrawlReport {
  int fetched = 0;
  int missing = 0;
  int bytes = 0;
  final List<Duration> durations = [];
  Stop? stoppedBy;
}

/// Runs [jobs] through [fetch] with at most [maxConcurrent] in flight.
///
/// A 429 or 5xx answer stops the crawl: requests already in flight finish,
/// no new one starts, and the report names the response. A 404 or 204 is
/// counted as missing and skipped.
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
      switch (result.status) {
        case 200:
          job.store(result.body);
          report.fetched++;
          report.bytes += result.body.length;
        case 204 || 404:
          report.missing++;
        case final status when status == 429 || status >= 500:
          report.stoppedBy ??= Stop(job.url, status);
        case final status:
          throw StateError('unexpected HTTP $status for ${job.url}');
      }
      onProgress?.call(report);
    }
  }

  // moveNext is synchronous, so the workers never take the same job.
  await Future.wait([for (var i = 0; i < maxConcurrent; i++) worker()]);
  return report;
}
