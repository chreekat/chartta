import 'package:flutter/widgets.dart';
import 'package:maplibre/maplibre.dart';

import '../location/gps.dart';
import '../modes/mode.dart' as modes;
import '../points/waypoint.dart';
import '../ui/crosshair.dart';
import '../ui/waypoint_mark.dart';
import 'style.dart';

/// Pallastunturi, the middle of the first test area.
const _initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// The map, drawn by MapLibre from the archive at [archivePath], turned as
/// [orientation] says, with [waypoints] on it. DESIGN.md's gestures only:
/// pan, scale-only pinch, double-tap-and-drag zoom, the rotation gesture
/// while the orientation is free, and the tap or long press of [drop], if
/// armed, sending where it touched to [onDrop]. A crosshair marks the
/// center while [drop] is the crosshair.
class MapView extends StatelessWidget {
  const MapView({
    required this.archivePath,
    required this.orientation,
    required this.waypoints,
    required this.drop,
    required this.onDrop,
    required this.onMapCreated,
    super.key,
  });

  final String archivePath;
  final modes.MapOrientation orientation;
  final List<Waypoint> waypoints;
  final modes.DropInput? drop;
  final void Function(Geographic position) onDrop;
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
    onClick: switch (drop) {
      modes.DropInput.tap => (event) => onDrop(event.point),
      modes.DropInput.hold || modes.DropInput.crosshair || null => null,
    },
    onLongClick: switch (drop) {
      modes.DropInput.hold => (event) => onDrop(event.point),
      modes.DropInput.tap || modes.DropInput.crosshair || null => null,
    },
    children: [
      if (drop == modes.DropInput.crosshair) const Center(child: Crosshair()),
      WidgetLayer(
        markers: [
          for (final waypoint in waypoints) ...[
            Marker(
              point: waypoint.position,
              size: const Size.square(WaypointMark.symbolSize),
              child: const WaypointSymbol(),
            ),
            Marker(
              point: waypoint.position,
              size: WaypointMark.labelSize,
              // The label's left edge at the point, clear of the symbol.
              alignment: Alignment.centerLeft,
              child: WaypointLabel(text: waypoint.label),
            ),
          ],
        ],
      ),
    ],
  );
}

/// Performs [effect] on the map, sending a waypoint it drops to [onDrop].
/// The camera jumps: nothing on the display slides.
Future<void> perform(
  MapController map,
  modes.Effect effect, {
  required void Function(Geographic position) onDrop,
}) async {
  switch (effect) {
    case modes.Effect.faceNorth:
      await map.moveCamera(const CameraUpdate.position(bearing: 0));
    case modes.Effect.centerOnPosition:
      final position = await phonePosition();
      if (position == null) return;
      await map.moveCamera(CameraUpdate.position(center: position));
    case modes.Effect.dropAtCenter:
      onDrop(map.getCamera().center);
  }
}
