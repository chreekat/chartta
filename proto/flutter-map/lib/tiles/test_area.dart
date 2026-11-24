import 'tile_range.dart';

/// Pallas-Yllästunturi national park plus Olos, the engine bake-off's slice.
const testArea = BoundingBox(
  south: 67.50,
  west: 23.55,
  north: 68.45,
  east: 24.65,
);

/// The zoom levels a trekker needs from the raster map.
const testZooms = ZoomRange(min: 8, max: 15);
