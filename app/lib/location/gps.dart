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

/// A fix of the phone's position. Null when it may not be read or no fix
/// arrives in time.
Future<Fix?> phonePosition() async {
  if (await _trouble(ask: true) != null) return null;
  try {
    final fix = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: _fixLimit,
      ),
    );
    return Fix.of(fix);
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
  const Fix(this.place, {required this.accuracyM});

  Fix.of(Position fix)
    : this(
        Place(lat: fix.latitude, lon: fix.longitude),
        accuracyM: fix.accuracy,
      );

  final Place place;

  /// The radius, in meters, the true position is likely within.
  final double accuracyM;
}

/// The position cannot be read, for [trouble].
final class Unavailable extends LocationEvent {
  const Unavailable(this.trouble);

  final LocationTrouble trouble;
}

/// The phone's position, a fix each second, for as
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
    // Fixes until the position stream fails or ends, or location goes off,
    // which the stream itself does not report.
    final fixes = StreamController<LocationEvent>();
    var failed = false;
    final positions =
        Geolocator.getPositionStream(
          // A fix each second, the receiver's own rate, standing still
          // too, so a missing one may mean a lost fix.
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.best,
            intervalDuration: const Duration(seconds: 1),
          ),
        ).listen(
          (fix) {
            if (!fixes.isClosed) {
              fixes.add(Fix.of(fix));
            }
          },
          onError: (Object _) {
            failed = true;
            fixes.close();
          },
          onDone: fixes.close,
        );
    final service = Geolocator.getServiceStatusStream().listen((status) {
      if (status == ServiceStatus.disabled) fixes.close();
    });
    yield* fixes.stream;
    await positions.cancel();
    await service.cancel();
    // A pause so a lasting failure does not spin.
    if (failed) await Future<void>.delayed(const Duration(seconds: 2));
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
