/// How bright the map is drawn. Pure Dart.
library;

/// The dimmest the map may be drawn, as the brightness of its white.
const minBrightness = 0.2;

/// The brightness the map is first drawn at.
const initialBrightness = 0.7;

/// [brightness] changed by [delta], kept between [minBrightness] and full.
double adjustBrightness(double brightness, double delta) =>
    (brightness + delta).clamp(minBrightness, 1);
