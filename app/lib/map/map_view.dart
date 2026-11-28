import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';

import '../location/gps.dart';
import '../modes/mode.dart' as modes;
import 'style.dart';

/// Pallastunturi, the middle of the first test area.
const _initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// The map, drawn by MapLibre from the archive at [archivePath], turned as
/// [orientation] says. DESIGN.md's gestures only: pan, scale-only pinch,
/// double-tap-and-drag zoom, and the rotation gesture while the
/// orientation is free.
class MapView extends StatelessWidget {
  const MapView({
    required this.archivePath,
    required this.orientation,
    required this.onMapCreated,
    super.key,
  });

  final String archivePath;
  final modes.MapOrientation orientation;
  final void Function(MapController controller) onMapCreated;

  @override
  Widget build(BuildContext context) => MapLibreMap(
    options: MapOptions(
      style: MapStyle.json(maastokarttaStyle(archivePath: archivePath)),
      initCamera: _initialCamera,
      movements: MapMovements(
        rotate: orientation == modes.MapOrientation.free,
        pitch: false,
      ),
      gestures: const MapGestures(
        doubleTap: false,
        twoFingerDrag: false,
        secondaryDrag: false,
        scrollWheel: false,
      ),
    ),
    onMapCreated: onMapCreated,
  );
}

/// Performs [effect] on the map. The camera jumps: nothing on the display
/// slides.
Future<void> perform(MapController map, modes.Effect effect) async {
  switch (effect) {
    case modes.Effect.faceNorth:
      await map.moveCamera(const CameraUpdate.position(bearing: 0));
    case modes.Effect.centerOnPosition:
      final position = await phonePosition();
      if (position == null) return;
      await map.moveCamera(CameraUpdate.position(center: position));
  }
}
