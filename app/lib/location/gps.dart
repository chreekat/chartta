import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../advisories/advisories.dart';
import '../geo/geo.dart';

/// How long a fix may take. A receiver that has been off for days needs
/// most of a minute under open sky.
const _fixLimit = Duration(seconds: 60);

/// Why the app cannot read the phone's position now, asking for the
/// location permission if it does not hold it and [ask] is set; null when
/// it can.
Future<LocationTrouble?> _trouble({required bool ask}) async {
  if (!await Geolocator.isLocationServiceEnabled()) return LocationTrouble.off;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied && ask) {
    permission = await Geolocator.requestPermission();
  }
  return switch (permission) {
    LocationPermission.denied ||
    LocationPermission.deniedForever ||
    LocationPermission.unableToDetermine => LocationTrouble.refused,
    LocationPermission.whileInUse || LocationPermission.always => null,
  };
}

/// The phone's position. Null when it may not be read or no fix arrives in
/// time.
Future<Place?> phonePosition() async {
  if (await _trouble(ask: true) != null) return null;
  try {
    final fix = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: _fixLimit,
      ),
    );
    return Place(lat: fix.latitude, lon: fix.longitude);
  } on TimeoutException {
    return null;
  } on LocationServiceDisabledException {
    return null;
  }
}

/// What the phone's location source has to say.
sealed class LocationEvent {
  const LocationEvent();
}

/// Tracking (re)began: fixes may follow.
final class Tracking extends LocationEvent {
  const Tracking();
}

/// A fix.
final class Fix extends LocationEvent {
  const Fix(this.place);

  final Place place;
}

/// The position cannot be read, for [trouble].
final class Unavailable extends LocationEvent {
  const Unavailable(this.trouble);

  final LocationTrouble trouble;
}

/// The phone's position as it moves, a fix per few meters walked, for as
/// long as it is listened to: when location is off or refused, it says
/// so, and tracks again once location comes back on or the app is
/// [resumed] (where a refused permission may have been granted).
Stream<LocationEvent> phoneLocation({required Stream<void> resumed}) async* {
  var ask = true;
  while (true) {
    final trouble = await _trouble(ask: ask);
    ask = false;
    if (trouble != null) {
      yield Unavailable(trouble);
      await _either(Geolocator.getServiceStatusStream(), resumed);
      continue;
    }
    yield const Tracking();
    try {
      yield* Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 5,
        ),
      ).map((fix) => Fix(Place(lat: fix.latitude, lon: fix.longitude)));
    } on Object {
      // Location went off, or the stream failed: check again, after a
      // pause so a lasting failure does not spin.
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
}

/// Completes on the first event from either [a] or [b].
Future<void> _either(Stream<Object?> a, Stream<Object?> b) {
  final done = Completer<void>();
  late final StreamSubscription<Object?> first;
  late final StreamSubscription<Object?> second;
  void finish(Object? _) {
    if (done.isCompleted) return;
    first.cancel();
    second.cancel();
    done.complete();
  }

  first = a.listen(finish, onError: finish);
  second = b.listen(finish, onError: finish);
  return done.future;
}
