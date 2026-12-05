import 'package:flutter/painting.dart';

/// The AH-64D's MPD symbology green (DESIGN.md, Visual).
const mpdGreen = Color(0xFF33FF33);

/// The chrome's first hue, in degrees: [mpdGreen]'s.
const double initialHue = 120;

/// [hue] turned by [fraction] of the whole wheel, wrapping around.
double adjustHue(double hue, double fraction) => (hue + fraction * 360) % 360;

/// The chrome's ink at [hue]: [mpdGreen] turned to it, its saturation
/// and lightness kept.
Color chromeInk(double hue) =>
    HSLColor.fromColor(mpdGreen).withHue(hue).toColor();
