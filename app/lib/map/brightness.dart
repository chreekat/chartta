/// How bright the map is drawn. Pure Dart.
library;

/// The dimmest the map may be drawn, as the brightness of its white.
const minBrightness = 0.2;

/// The brightness the map is first drawn at.
const initialBrightness = 0.7;

/// [brightness] changed by [fraction] of the range from [minBrightness]
/// to full, and kept within it.
double adjustBrightness(double brightness, double fraction) =>
    (brightness + fraction * (1 - minBrightness)).clamp(minBrightness, 1);
