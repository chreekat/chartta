import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:maplibre/maplibre.dart';

/// Finds the user's position; null when there is none to be had.
typedef Locate = Future<Geographic?> Function();

/// How long a fix may take. A receiver that has been off for days needs
/// most of a minute under open sky.
const _fixLimit = Duration(seconds: 60);

/// The phone's position, asking for the location permission if the app
/// does not hold it. Null when location is off, the permission is refused,
/// or no fix arrives in time.
Future<Geographic?> phonePosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) return null;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  switch (permission) {
    case LocationPermission.denied ||
        LocationPermission.deniedForever ||
        LocationPermission.unableToDetermine:
      return null;
    case LocationPermission.whileInUse || LocationPermission.always:
  }
  try {
    final fix = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: _fixLimit,
      ),
    );
    return Geographic(lon: fix.longitude, lat: fix.latitude);
  } on TimeoutException {
    return null;
  } on LocationServiceDisabledException {
    return null;
  }
}
