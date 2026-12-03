/// Advisories, as the EUFD shows them, and whether the phone's position is
/// current. Pure Dart.
library;

/// Why the phone's position cannot be read.
enum LocationTrouble {
  /// Location is off.
  off,

  /// The app may not read it.
  refused,
}

/// An advisory: something the user should know that the display does not
/// otherwise show.
enum Advisory { locationOff, locationRefused, noFix }

/// How long without a fix before checking for one: the fix interval, and
/// some slack.
const fixOverdue = Duration(seconds: 10);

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

/// Whether a check for a fix is due at [now]: tracking, with no fix since
/// [lastFix] or, before the first, since tracking began at [trackingSince]
/// for [fixOverdue], and no check under way or failed.
bool fixCheckDue({
  required LocationTrouble? trouble,
  required DateTime? lastFix,
  required DateTime? trackingSince,
  required FixCheck check,
  required DateTime now,
}) => switch ((trouble, check, lastFix ?? trackingSince)) {
  (null, FixCheck.idle, final since?) => now.difference(since) > fixOverdue,
  _ => false,
};

/// Whether the phone's position is current.
enum Freshness { live, stale }

/// Whether the phone's position is current: not while location [trouble]
/// keeps it from being read, nor once a [check] for a fix failed.
Freshness freshness({
  required LocationTrouble? trouble,
  required FixCheck check,
}) => switch ((trouble, check)) {
  (null, FixCheck.idle || FixCheck.checking) => Freshness.live,
  _ => Freshness.stale,
};

/// The advisories in force: location [trouble], if any, or else no fix,
/// once a [check] for one failed.
Set<Advisory> activeAdvisories({
  required LocationTrouble? trouble,
  required FixCheck check,
}) => switch ((trouble, check)) {
  (LocationTrouble.off, _) => {Advisory.locationOff},
  (LocationTrouble.refused, _) => {Advisory.locationRefused},
  (null, FixCheck.failed) => {Advisory.noFix},
  (null, FixCheck.idle || FixCheck.checking) => {},
};

/// The [active] advisories still to show, in a fixed order, less those
/// the user [cleared].
List<Advisory> shownAdvisories(Set<Advisory> active, Set<Advisory> cleared) => [
  for (final advisory in Advisory.values)
    if (active.contains(advisory) && !cleared.contains(advisory)) advisory,
];

/// The [cleared] advisories that are still [active]: one that is no longer
/// in force shows again if it returns.
Set<Advisory> stillCleared(Set<Advisory> cleared, Set<Advisory> active) =>
    cleared.intersection(active);

/// [advisory] as the EUFD writes it.
String advisoryText(Advisory advisory) => switch (advisory) {
  Advisory.locationOff => 'LOCATION OFF',
  Advisory.locationRefused => 'LOCATION REFUSED',
  Advisory.noFix => 'NO GPS FIX',
};
