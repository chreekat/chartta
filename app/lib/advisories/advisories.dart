/// Advisories, as the EUFD shows them. Pure Dart.
library;

import '../tracking/tracking.dart';

/// An advisory: something the user should know that the display does not
/// otherwise show.
enum Advisory { locationOff, locationRefused, noFix }

/// The advisories in force while [tracking]: location trouble, if any, or
/// else no fix, once a check for one failed.
Set<Advisory> activeAdvisories(Tracking tracking) =>
    switch ((tracking.trouble, tracking.check)) {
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
