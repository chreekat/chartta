import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../geo/geo.dart';

/// How long a fix may take. A receiver that has been off for days needs
/// most of a minute under open sky.
const _fixLimit = Duration(seconds: 60);

/// Whether the app may read the phone's position, asking for the location
/// permission if it does not hold it. False when location is off or the
/// permission is refused.
Future<bool> _mayLocate() async {
  if (!await Geolocator.isLocationServiceEnabled()) return false;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  return switch (permission) {
    LocationPermission.denied ||
    LocationPermission.deniedForever ||
    LocationPermission.unableToDetermine => false,
    LocationPermission.whileInUse || LocationPermission.always => true,
  };
}

/// The phone's position. Null when it may not be read or no fix arrives in
/// time.
Future<Place?> phonePosition() async {
  if (!await _mayLocate()) return null;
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

/// The phone's position as it moves, a fix per few meters walked; empty
/// when it may not be read.
Stream<Place> phonePositions() async* {
  if (!await _mayLocate()) return;
  yield* Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 5,
    ),
  ).map((fix) => Place(lat: fix.latitude, lon: fix.longitude));
}
