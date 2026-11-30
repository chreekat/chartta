import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';

import '../modes/mode.dart' as modes;
import '../points/waypoint.dart';
import '../ui/waypoint_mark.dart';
import 'style.dart';

/// Pallastunturi, the middle of the first test area.
const _initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// The map, drawn by MapLibre from the archive at [archivePath], turned as
/// [orientation] says, with [waypoints] on it and the [route] through them
/// as a line. DESIGN.md's gestures only:
/// pan, scale-only pinch, the rotation gesture
/// while the orientation is free, and, when [tap] is set, a tap sending
/// where it touched to [onTap]. The waypoint at index [reviewed] has its
/// label in inverse video.
class MapView extends StatelessWidget {
  const MapView({
    required this.archivePath,
    required this.orientation,
    required this.waypoints,
    required this.route,
    required this.reviewed,
    required this.tap,
    required this.onTap,
    required this.onMapCreated,
    super.key,
  });

  final String archivePath;
  final modes.MapOrientation orientation;
  final List<Waypoint> waypoints;

  /// The route's waypoints, in order.
  final List<Waypoint> route;
  final int? reviewed;
  final modes.MapTap? tap;

  /// Where a tap touched, on the map and on the screen.
  final void Function(Geographic position, Offset screen) onTap;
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
        doubleTapDrag: false,
        twoFingerDrag: false,
        secondaryDrag: false,
        scrollWheel: false,
      ),
    ),
    onMapCreated: onMapCreated,
    onClick: switch (tap) {
      modes.MapTap() => (event) => onTap(event.point, event.screenPoint),
      null => null,
    },
    layers: [
      if (route.length > 1)
        PolylineLayer(
          polylines: [
            Feature(
              geometry: LineString.from([
                for (final waypoint in route) waypoint.position,
              ]),
            ),
          ],
          color: .literal(Theme.of(context).colorScheme.onSurface),
          width: const .literal(2.5),
        ),
    ],
    children: [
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
              child: WaypointLabel(
                text: waypoint.label,
                display: waypoint.index == reviewed
                    ? modes.KeyDisplay.inverse
                    : modes.KeyDisplay.plain,
              ),
            ),
          ],
        ],
      ),
    ],
  );
}

/// Performs [effect] on the map, getting the phone's position from
/// [locate]. The camera jumps: nothing on the display slides.
Future<void> perform(
  MapController map,
  modes.Effect effect, {
  required Future<Geographic?> Function() locate,
}) async {
  switch (effect) {
    case modes.Effect.faceNorth:
      await map.moveCamera(const CameraUpdate.position(bearing: 0));
    case modes.Effect.centerOnPosition:
      final position = await locate();
      if (position == null) return;
      await map.moveCamera(CameraUpdate.position(center: position));
  }
}

/// Zooms the map in by [levels], or out when they are negative.
Future<void> zoomBy(MapController map, double levels) =>
    map.moveCamera(CameraUpdate.position(zoom: map.getCamera().zoom + levels));

/// Draws the map's white at [brightness], dimming the rest with it, in
/// place: the style does not reload.
void setBrightness(MapController map, double brightness) {
  if (map.style?.layers[mapLayer] case final RasterStyleLayer layer) {
    layer.brightnessMax = .literal(brightness);
  }
}
