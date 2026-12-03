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

/// How long a fix stays current.
const fixLifetime = Duration(seconds: 30);

/// Whether the phone's position is current.
enum Freshness { live, stale }

/// Whether a fix taken at [lastFix] is still current at [now].
Freshness freshness(DateTime? lastFix, DateTime now) =>
    lastFix != null && now.difference(lastFix) <= fixLifetime
    ? Freshness.live
    : Freshness.stale;

/// The advisories in force at [now]: location [trouble], if any, or else
/// no fix for [fixLifetime], counting from [lastFix] or, before the
/// first, from when tracking began, [trackingSince].
Set<Advisory> activeAdvisories({
  required LocationTrouble? trouble,
  required DateTime? lastFix,
  required DateTime? trackingSince,
  required DateTime now,
}) => switch (trouble) {
  LocationTrouble.off => {Advisory.locationOff},
  LocationTrouble.refused => {Advisory.locationRefused},
  null => switch (lastFix ?? trackingSince) {
    final since? when now.difference(since) > fixLifetime => {Advisory.noFix},
    _ => {},
  },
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
