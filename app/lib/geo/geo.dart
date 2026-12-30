/// Places on the Earth and the geometry between them. Pure Dart.
library;

import 'dart:math';

/// A place on the Earth, held as WGS 84 latitude and longitude.
final class Place {
  const Place({required this.lat, required this.lon});

  /// North positive.
  final double lat;

  /// East positive.
  final double lon;

  @override
  bool operator ==(Object other) =>
      other is Place && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => 'Place(lat: $lat, lon: $lon)';
}

/// The mean radius of the Earth, in kilometers.
const double _earthRadiusKm = 6371.0088;

double _rad(double degrees) => degrees * pi / 180;

/// The great-circle distance from [a] to [b], in kilometers.
double distanceKm(Place a, Place b) {
  final dLat = _rad(b.lat - a.lat);
  final dLon = _rad(b.lon - a.lon);
  final h =
      pow(sin(dLat / 2), 2) +
      cos(_rad(a.lat)) * cos(_rad(b.lat)) * pow(sin(dLon / 2), 2);
  return 2 * _earthRadiusKm * asin(sqrt(h));
}

/// The length of the straight lines from each of [points] to the next, in
/// kilometers.
double pathKm(List<Place> points) {
  var km = 0.0;
  for (var i = 1; i < points.length; i++) {
    km += distanceKm(points[i - 1], points[i]);
  }
  return km;
}

/// The initial great-circle bearing from [a] to [b], in true degrees,
/// from 0 up to 360.
double bearingDegrees(Place a, Place b) {
  final dLon = _rad(b.lon - a.lon);
  final y = sin(dLon) * cos(_rad(b.lat));
  final x =
      cos(_rad(a.lat)) * sin(_rad(b.lat)) -
      sin(_rad(a.lat)) * cos(_rad(b.lat)) * cos(dLon);
  return (atan2(y, x) * 180 / pi) % 360;
}

/// [degrees] as the TSD writes a heading: whole degrees, three digits.
String headingText(double degrees) =>
    (degrees.round() % 360).toString().padLeft(3, '0');

/// [place] as the TSD writes latitude and longitude: hemisphere, whole
/// degrees, and minutes to the hundredth.
String latLonText(Place place) =>
    '${_angle(place.lat, 'N', 'S', 2)} ${_angle(place.lon, 'E', 'W', 3)}';

/// [degrees] as hemisphere, whole degrees padded to [digits], and minutes
/// to the hundredth.
String _angle(double degrees, String positive, String negative, int digits) {
  final hundredths = (degrees.abs() * 6000).round();
  final whole = (hundredths ~/ 6000).toString().padLeft(digits, '0');
  final minutes = (hundredths % 6000 / 100).toStringAsFixed(2);
  return '${degrees < 0 ? negative : positive}$whole $minutes';
}

/// The place written in [text] as [latLonText] writes it or as the TSD's
/// keyboard takes it, or null if [text] is no such place.
///
/// Each half is a hemisphere, whole degrees in 2 (latitude) or 3 (longitude)
/// digits, and minutes either with a decimal point or as exactly four digits,
/// MMhh. Case and whitespace between the parts are ignored.
Place? placeFromText(String text) {
  final match = _latLonPattern.firstMatch(text);
  if (match == null) return null;
  final lat = _degrees(match[1]!, match[2]!, match[3]!, 90);
  final lon = _degrees(match[4]!, match[5]!, match[6]!, 180);
  if (lat == null || lon == null) return null;
  return Place(lat: lat, lon: lon);
}

final _latLonPattern = RegExp(
  r'^\s*([NS])\s*(\d{2})\s*(\d{4}|\d{1,2}\.\d+)'
  r'\s*([EW])\s*(\d{3})\s*(\d{4}|\d{1,2}\.\d+)\s*$',
  caseSensitive: false,
);

/// Signed degrees from a hemisphere letter, whole degrees and minutes, or
/// null if the minutes reach 60 or the angle exceeds [limit].
double? _degrees(String hemisphere, String whole, String minutes, int limit) {
  final min = minutes.contains('.')
      ? double.parse(minutes)
      : int.parse(minutes) / 100;
  if (min >= 60) return null;
  final degrees = int.parse(whole) + min / 60;
  if (degrees > limit) return null;
  return 'SW'.contains(hemisphere.toUpperCase()) ? -degrees : degrees;
}

/// A closed ring of [points] places around [center], [km] from it, for
/// drawing a circle of that radius on the map.
List<Place> circleAround(Place center, double km, {int points = 48}) {
  final kmPerLat = _earthRadiusKm * pi / 180;
  final kmPerLon = kmPerLat * cos(_rad(center.lat));
  final ring = [
    for (var i = 0; i < points; i++)
      Place(
        lat: center.lat + km * cos(2 * pi * i / points) / kmPerLat,
        lon: center.lon + km * sin(2 * pi * i / points) / kmPerLon,
      ),
  ];
  return [...ring, ring.first];
}
