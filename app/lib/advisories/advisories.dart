/// Advisories, as the EUFD shows them. Pure Dart.
library;

import '../tracking/tracking.dart';

/// An advisory: something the user should know that the display does not
/// otherwise show.
enum Advisory {
  locationOff,
  locationRefused,
  noFix,

  /// The place on the display has no detailed map to fetch.
  noDetail,

  /// The detailed map of the place on the display could not be fetched.
  detailNotReached,

  /// Whose the map is, OpenStreetMap's.
  openStreetMapCredit,

  /// Whose the map is, the National Land Survey of Finland's.
  landSurveyCredit,
}

/// The advisories in force while [tracking]: location trouble, if any, or
/// else no fix, once a check for one failed; what the map lacks in [detail],
/// if anything; and the map's [credits].
Set<Advisory> activeAdvisories(
  Tracking tracking, {
  Advisory? detail,
  Set<Advisory> credits = const {},
}) => {
  ...switch ((tracking.trouble, tracking.check)) {
    (LocationTrouble.off, _) => {Advisory.locationOff},
    (LocationTrouble.refused, _) => {Advisory.locationRefused},
    (null, FixCheck.failed) => {Advisory.noFix},
    (null, FixCheck.idle || FixCheck.checking) => {},
  },
  ?detail,
  ...credits,
};

/// How long a credit shows before it clears itself.
const creditShown = Duration(minutes: 2);

/// When each of the [credits] in force at [now] came into force, those of
/// [since] having been in force before.
Map<Advisory, DateTime> creditsSince(
  Map<Advisory, DateTime> since,
  Set<Advisory> credits,
  DateTime now,
) => {for (final credit in credits) credit: since[credit] ?? now};

/// The credits shown long enough at [now], in force [since].
Set<Advisory> creditsDone(Map<Advisory, DateTime> since, DateTime now) => {
  for (final MapEntry(key: credit, value: from) in since.entries)
    if (now.difference(from) >= creditShown) credit,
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
  Advisory.noDetail => 'NO MAP DETAIL HERE',
  Advisory.detailNotReached => 'MAP DETAIL NOT REACHED',
  Advisory.openStreetMapCredit => 'MAP © OPENSTREETMAP',
  Advisory.landSurveyCredit => 'MAP © MAANMITTAUSLAITOS',
};
