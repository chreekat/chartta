/// Magnetic declination from the World Magnetic Model, and magnetic
/// bearings. Pure Dart.
library;

import 'dart:math';

import 'geo.dart';
import 'wmm2025.dart';

/// The WGS 84 ellipsoid's semi-major axis, in kilometers.
const double _a = 6378.137;

/// The WGS 84 ellipsoid's flattening.
const double _f = 1 / 298.257223563;

/// The model's reference radius, in kilometers.
const double _referenceRadius = 6371.2;

/// The model's highest degree.
const int _degrees = 12;

/// The angle from true north to magnetic north at [lat], [lon] (geodetic
/// degrees), [heightKm] above the ellipsoid, in decimal [year]: degrees,
/// east positive.
double declinationAt({
  required double lat,
  required double lon,
  required double heightKm,
  required double year,
}) {
  double rad(double degrees) => degrees * pi / 180;
  final phi = rad(lat);
  final lambda = rad(lon);

  // Geodetic to geocentric spherical coordinates.
  final e2 = _f * (2 - _f);
  final rc = _a / sqrt(1 - e2 * pow(sin(phi), 2));
  final p = (rc + heightKm) * cos(phi);
  final z = (rc * (1 - e2) + heightKm) * sin(phi);
  final r = sqrt(p * p + z * z);
  final phiC = asin(z / r);

  // Associated Legendre functions of cos(colatitude) and their
  // derivatives by colatitude, Gauss-normalized, then the Schmidt factors.
  final ct = sin(phiC);
  final st = cos(phiC);
  final size = _degrees + 1;
  final pnm = List.generate(size, (_) => List.filled(size, 0.0));
  final dp = List.generate(size, (_) => List.filled(size, 0.0));
  final schmidt = List.generate(size, (_) => List.filled(size, 0.0));
  pnm[0][0] = 1;
  schmidt[0][0] = 1;
  for (var n = 1; n <= _degrees; n++) {
    schmidt[n][0] = schmidt[n - 1][0] * (2 * n - 1) / n;
    for (var m = 0; m <= n; m++) {
      if (m > 0) {
        schmidt[n][m] =
            schmidt[n][m - 1] * sqrt((n - m + 1) * (m == 1 ? 2 : 1) / (n + m));
      }
      if (n == m) {
        pnm[n][m] = st * pnm[n - 1][m - 1];
        dp[n][m] = st * dp[n - 1][m - 1] + ct * pnm[n - 1][m - 1];
      } else {
        final k = n > 1
            ? ((n - 1) * (n - 1) - m * m) / ((2 * n - 1) * (2 * n - 3))
            : 0.0;
        final before = n > 1 && m <= n - 2 ? pnm[n - 2][m] : 0.0;
        final dBefore = n > 1 && m <= n - 2 ? dp[n - 2][m] : 0.0;
        pnm[n][m] = ct * pnm[n - 1][m] - k * before;
        dp[n][m] = ct * dp[n - 1][m] - st * pnm[n - 1][m] - k * dBefore;
      }
    }
  }

  // The field's north, east and down components, geocentric.
  final dt = year - wmmEpoch;
  var north = 0.0;
  var east = 0.0;
  var down = 0.0;
  for (final (n, m, g0, h0, gDot, hDot) in wmmCoefficients) {
    final g = (g0 + dt * gDot) * schmidt[n][m];
    final h = (h0 + dt * hDot) * schmidt[n][m];
    final ar = pow(_referenceRadius / r, n + 2);
    final cosM = cos(m * lambda);
    final sinM = sin(m * lambda);
    final along = g * cosM + h * sinM;
    north += ar * along * dp[n][m];
    east += ar * m * (g * sinM - h * cosM) * pnm[n][m] / st;
    down -= ar * (n + 1) * along * pnm[n][m];
  }

  // Rotated to the geodetic frame; east is unchanged.
  final psi = phiC - phi;
  final x = north * cos(psi) - down * sin(psi);
  return atan2(east, x) * 180 / pi;
}

/// [date] as a decimal year.
double decimalYear(DateTime date) {
  final utc = date.toUtc();
  final start = DateTime.utc(utc.year);
  final end = DateTime.utc(utc.year + 1);
  return utc.year +
      utc.difference(start).inMicroseconds /
          end.difference(start).inMicroseconds;
}

/// The declination at [place], on the ground, on [date]; see
/// [declinationAt].
double declination(Place place, DateTime date) => declinationAt(
  lat: place.lat,
  lon: place.lon,
  heightKm: 0,
  year: decimalYear(date),
);

/// The bearing from [a] to [b] against magnetic north at [a] on [date],
/// in degrees from 0 up to 360: what a compass reads. In Lapland the
/// declination is around 13° east, enough to miss a point by hundreds of
/// meters over a few kilometers walking a true bearing on a compass.
double magneticBearing(Place a, Place b, DateTime date) =>
    (bearingDegrees(a, b) - declination(a, date)) % 360;
