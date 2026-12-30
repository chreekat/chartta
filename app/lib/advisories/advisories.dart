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
