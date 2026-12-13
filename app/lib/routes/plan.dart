/// The plan: how long the way to a point should take, before any
/// measurement. Pure Dart.
library;

/// The planned walking speed, in km/h.
const plannedKmh = 4.0;

/// The planned time to cover [km].
Duration plannedEte(double km) =>
    Duration(seconds: (km / plannedKmh * 3600).round());
