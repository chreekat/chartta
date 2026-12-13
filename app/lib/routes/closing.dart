/// How fast navigation's destination draws near, and when it is reached
/// at that pace. Pure Dart.
library;

/// The phone's straight-line distances to the destination, in kilometers,
/// at the times of the fixes they were taken from, oldest first, kept for
/// [closingWindow].
final class Closing {
  const Closing({this.destination, this.samples = const [], this.carried});

  /// The waypoint the distances are to; null without one.
  final int? destination;

  final List<(DateTime, double)> samples;

  /// The closing speed to the previous destination, in km/h, if it had
  /// one.
  final double? carried;
}

/// How far back distances count toward the closing speed.
const closingWindow = Duration(minutes: 5);

/// How long the distances must span to give a closing speed.
const closingSpan = Duration(seconds: 15);

/// The closing speed below which there is no ETE, in km/h: about a
/// tenth of walking pace.
const minClosingKmh = 0.5;

/// The longest ETE shown, as on the TSD.
const maxEte = Duration(hours: 10);

/// [closing] with the distance [km] to [destination] at [at], those past
/// [closingWindow] dropped; a new destination starts the distances over,
/// carrying the closing speed so far.
Closing closingAfter(
  Closing closing,
  int? destination,
  DateTime at,
  double km,
) {
  if (destination != closing.destination) {
    return Closing(
      destination: destination,
      samples: [if (destination != null) (at, km)],
      carried: closingSpeed(closing),
    );
  }
  if (destination == null) return closing;
  final samples = closing.samples;
  // A fix out of order adds nothing.
  if (samples.isNotEmpty && !at.isAfter(samples.last.$1)) return closing;
  final from = at.subtract(closingWindow);
  return Closing(
    destination: destination,
    samples: [
      for (final sample in samples)
        if (!sample.$1.isBefore(from)) sample,
      (at, km),
    ],
    carried: closing.carried,
  );
}

/// How fast the distance in [closing] shrinks, in km/h: the slope of the
/// line through its distances over time, so the jitter of single fixes
/// averages out, and a winding trail slows it as it should; until they span [closingSpan], the speed carried from
/// the previous destination, if any.
double? closingSpeed(Closing closing) {
  final samples = closing.samples;
  if (samples.isEmpty ||
      samples.last.$1.difference(samples.first.$1) < closingSpan) {
    return closing.carried;
  }
  final t0 = samples.first.$1;
  double hoursOf(DateTime t) =>
      t.difference(t0).inMicroseconds / Duration.microsecondsPerHour;
  final n = samples.length;
  final meanT = samples.map((s) => hoursOf(s.$1)).reduce((a, b) => a + b) / n;
  final meanD = samples.map((s) => s.$2).reduce((a, b) => a + b) / n;
  var covariance = 0.0;
  var variance = 0.0;
  for (final (t, km) in samples) {
    final dt = hoursOf(t) - meanT;
    covariance += dt * (km - meanD);
    variance += dt * dt;
  }
  return -covariance / variance;
}

/// The time to cover [km] at [closingKmh]; null below [minClosingKmh] or
/// past [maxEte].
Duration? ete(double km, double? closingKmh) {
  if (closingKmh == null || closingKmh < minClosingKmh) return null;
  final time = Duration(seconds: (km / closingKmh * 3600).round());
  return time > maxEte ? null : time;
}

/// [ete] as the TSD shows it: HH:MM from five minutes on, M:SS under.
String eteText(Duration ete) {
  String two(int n) => n.toString().padLeft(2, '0');
  return ete >= const Duration(minutes: 5)
      ? '${two(ete.inHours)}:${two(ete.inMinutes % 60)}'
      : '${ete.inMinutes}:${two(ete.inSeconds % 60)}';
}
