/// The display grid: square, fixed to the screen, an intersection at its
/// center. Pure Dart.
library;

import 'dart:math';

/// The side of a grid square on a display [width] by [height]: three
/// squares across its narrow side.
double gridSquare({required double width, required double height}) =>
    min(width, height) / 3;

/// The grid status: a square's side of [km], as the TSD writes it.
String gridStatus(double km) => switch (km) {
  >= 10 => '${km.round()}KM',
  >= 1 => '${km.toStringAsFixed(1)}KM',
  _ => '${(km * 100).round() * 10}M',
};
