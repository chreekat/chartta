/// Following the phone's position: what the location source says, and
/// where that leaves the last fix. Pure Dart.
library;

import '../geo/geo.dart';

/// Why the phone's position cannot be read.
enum LocationTrouble {
  /// Location is off.
  off,

  /// The app may not read it.
  refused,
}

/// What the phone's location source has to say.
sealed class LocationEvent {
  const LocationEvent();
}

/// Tracking (re)began: fixes may follow.
final class TrackingStarted extends LocationEvent {
  const TrackingStarted();
}

/// A fix.
final class Fix extends LocationEvent {
  const Fix(this.place, {required this.accuracyM, required this.at});

  final Place place;

  /// The radius, in meters, the true position is likely within.
  final double accuracyM;

  /// When the fix was taken, which may be before it arrived.
  final DateTime at;
}

/// The position cannot be read, for [trouble].
final class Unavailable extends LocationEvent {
  const Unavailable(this.trouble);

  final LocationTrouble trouble;
}

/// Where a check for a fix stands: asking the phone for one outright,
/// once the regular fixes stop, before calling the fix lost.
enum FixCheck {
  /// No check: fixes are coming.
  idle,

  /// Asking for a fix.
  checking,

  /// The check found none: the fix is lost.
  failed,
}

/// Whether the phone's position is current.
enum Freshness { live, stale }

/// How long without a fix before checking for one: the fix interval, and
/// some slack.
const fixOverdue = Duration(seconds: 10);

/// The phone's position as tracked: the last fix, and what stands between
/// it and the next.
final class Tracking {
  const Tracking({
    this.here,
    this.accuracyM,
    this.lastFix,
    this.since,
    this.trouble,
    this.check = FixCheck.idle,
  });

  /// The last fix's position.
  final Place? here;

  /// The last fix's accuracy, in meters.
  final double? accuracyM;

  /// When the last fix came.
  final DateTime? lastFix;

  /// When tracking last began.
  final DateTime? since;

  /// Why the position cannot be read, if it cannot.
  final LocationTrouble? trouble;
  final FixCheck check;

  Tracking _with({
    DateTime? since,
    LocationTrouble? trouble,
    FixCheck check = FixCheck.idle,
  }) => Tracking(
    here: here,
    accuracyM: accuracyM,
    lastFix: lastFix,
    since: since ?? this.since,
    trouble: trouble,
    check: check,
  );

  @override
  bool operator ==(Object other) =>
      other is Tracking &&
      other.here == here &&
      other.accuracyM == accuracyM &&
      other.lastFix == lastFix &&
      other.since == since &&
      other.trouble == trouble &&
      other.check == check;

  @override
  int get hashCode =>
      Object.hash(here, accuracyM, lastFix, since, trouble, check);

  @override
  String toString() =>
      'Tracking(here: $here, accuracyM: $accuracyM, lastFix: $lastFix, '
      'since: $since, trouble: $trouble, check: $check)';
}

/// [tracking] after [event], at [now]. Any event ends a check under way:
/// a fix or trouble settles it, and tracking starting anew begins the wait
/// for a fix afresh.
Tracking track(Tracking tracking, LocationEvent event, DateTime now) =>
    switch (event) {
      TrackingStarted() => tracking._with(since: now),
      Fix(:final place, :final accuracyM) => Tracking(
        here: place,
        accuracyM: accuracyM,
        lastFix: now,
        since: tracking.since,
      ),
      Unavailable(:final trouble) => tracking._with(trouble: trouble),
    };

/// Whether a check for a fix is due at [now]: tracking, with no fix for
/// [fixOverdue] since the last one or since tracking began, whichever was
/// later, and no check under way or failed.
bool checkDue(Tracking tracking, DateTime now) =>
    switch ((tracking.trouble, tracking.check, _latest(tracking))) {
      (null, FixCheck.idle, final from?) => now.difference(from) > fixOverdue,
      _ => false,
    };

DateTime? _latest(Tracking t) => switch ((t.lastFix, t.since)) {
  (final fix?, final since?) => fix.isAfter(since) ? fix : since,
  (final fix, final since) => fix ?? since,
};

/// [tracking] with a check for a fix under way.
Tracking checking(Tracking tracking) =>
    tracking._with(trouble: tracking.trouble, check: FixCheck.checking);

/// [tracking] once the check for a fix ends at [now]: with its [fix], or,
/// without one, the fix lost. A check no longer under way, settled by an
/// event meanwhile, changes nothing.
Tracking checked(Tracking tracking, Fix? fix, DateTime now) =>
    switch ((tracking.check, fix)) {
      (FixCheck.checking, final fix?) => track(tracking, fix, now),
      (FixCheck.checking, null) => tracking._with(
        trouble: tracking.trouble,
        check: FixCheck.failed,
      ),
      _ => tracking,
    };

/// Whether the position is current: not while trouble keeps it from being
/// read, nor once a check for a fix failed.
Freshness freshness(Tracking tracking) =>
    switch ((tracking.trouble, tracking.check)) {
      (null, FixCheck.idle || FixCheck.checking) => Freshness.live,
      _ => Freshness.stale,
    };
