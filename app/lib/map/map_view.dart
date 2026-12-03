import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';

import '../tracking/tracking.dart';
import '../geo/geo.dart';
import '../modes/mode.dart' as modes;
import '../points/waypoint.dart';
import '../ui/ownship_mark.dart';
import '../ui/waypoint_mark.dart';
import 'geographic.dart';
import 'style.dart';

/// Pallastunturi, the middle of the first test area.
const _initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// The map, drawn by MapLibre from the archive at [archivePath], turned as
/// [orientation] says, with [waypoints] on it and the [route] through them
/// as a line, the phone at [here], and a direct route from it to
/// [direct]. DESIGN.md's gestures only:
/// pan, scale-only pinch, the rotation gesture
/// while the orientation is free, and, when [tap] is set, a tap sending
/// where it touched to [onTap]. The waypoint at index [reviewed] has its
/// label in inverse video. The map's white is drawn at [brightness].
class MapView extends StatefulWidget {
  const MapView({
    required this.archivePath,
    required this.brightness,
    required this.here,
    required this.hereFreshness,
    required this.accuracyM,
    required this.orientation,
    required this.waypoints,
    required this.route,
    required this.direct,
    required this.reviewed,
    required this.tap,
    required this.onTap,
    required this.onMapCreated,
    required this.onScale,
    required this.onPanned,
    super.key,
  });

  final String archivePath;
  final double brightness;

  /// The phone's position, if known.
  final Place? here;

  /// Whether [here] is current.
  final Freshness hereFreshness;

  /// The radius, in meters, the phone is likely within of [here], drawn
  /// as a ring around it; none when null.
  final double? accuracyM;
  final modes.MapOrientation orientation;
  final List<Waypoint> waypoints;

  /// The route's waypoints, in order.
  final List<Waypoint> route;

  /// The waypoint a direct route goes to, if one is set.
  final Waypoint? direct;
  final int? reviewed;
  final modes.MapTap? tap;

  /// Where a tap touched, on the map and on the screen.
  final void Function(Place position, Offset screen) onTap;
  final void Function(MapController controller) onMapCreated;

  /// The map's scale at the display's center, in meters per logical
  /// pixel, each time it changes.
  final void Function(double metersPerPixel) onScale;

  /// The user starting to move the map by a gesture.
  final VoidCallback onPanned;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  /// The style, fixed for the map's life: a new one would reload it.
  late final _style = MapStyle.json(
    maastokarttaStyle(
      archivePath: widget.archivePath,
      brightness: widget.brightness,
    ),
  );

  StyleController? _loaded;
  MapController? _controller;

  void _reportScale(Geographic center) {
    if (_controller case final map?) {
      widget.onScale(map.getMetersPerPixelAtLatitude(center.lat));
    }
  }

  @override
  void didUpdateWidget(MapView old) {
    super.didUpdateWidget(old);
    if (_loaded case final style? when widget.brightness != old.brightness) {
      _setBrightness(style, widget.brightness);
    }
  }

  @override
  Widget build(BuildContext context) => MapLibreMap(
    options: MapOptions(
      style: _style,
      initCamera: _initialCamera,
      movements: MapMovements(
        rotate: widget.orientation == modes.MapOrientation.free,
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
    onMapCreated: (controller) {
      _controller = controller;
      widget.onMapCreated(controller);
    },
    onCameraMove: (event) => _reportScale(event.camera.center),
    onCameraMoveStart: (event) {
      if (event.reason == CameraChangeReason.gesture) widget.onPanned();
    },
    onStyleLoaded: (style) {
      if (_controller case final map?) _reportScale(map.getCamera().center);
      _loaded = style;
      _setBrightness(style, widget.brightness);
    },
    onClick: switch (widget.tap) {
      modes.MapTap() => (event) => widget.onTap(
        event.point.place,
        event.screenPoint,
      ),
      null => null,
    },
    layers: [
      if ((widget.here, widget.accuracyM) case (final here?, final meters?))
        PolygonLayer(
          polygons: [
            Feature(
              geometry: Polygon.from([
                [
                  for (final p in circleAround(here, meters / 1000))
                    p.geographic,
                ],
              ]),
            ),
          ],
          color: const .literal(OwnshipSymbol.blue),
          opacity: const .literal(0.15),
          outlineColor: .literal(OwnshipSymbol.blue.withValues(alpha: 0.6)),
        ),
      if (widget.route.length > 1)
        PolylineLayer(
          polylines: [
            Feature(
              geometry: LineString.from([
                for (final waypoint in widget.route)
                  waypoint.position.geographic,
              ]),
            ),
          ],
          // Partial intensity while a direct route is drawn.
          color: .literal(switch (widget.direct) {
            Waypoint() => Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.5),
            null => Theme.of(context).colorScheme.onSurface,
          }),
          width: const .literal(2.5),
        ),
      if ((widget.here, widget.direct) case (final here?, final direct?))
        PolylineLayer(
          polylines: [
            Feature(
              geometry: LineString.from([
                here.geographic,
                direct.position.geographic,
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
          if (widget.here case final here?)
            Marker(
              point: here.geographic,
              size: const Size.square(OwnshipSymbol.size),
              child: OwnshipSymbol(freshness: widget.hereFreshness),
            ),
          for (final waypoint in widget.waypoints) ...[
            Marker(
              point: waypoint.position.geographic,
              size: const Size.square(WaypointMark.symbolSize),
              child: const WaypointSymbol(),
            ),
            Marker(
              point: waypoint.position.geographic,
              size: WaypointMark.labelSize,
              // The label's left edge at the point, clear of the symbol.
              alignment: Alignment.centerLeft,
              child: WaypointLabel(
                text: waypoint.label,
                display: waypoint.index == widget.reviewed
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
  required Future<Place?> Function() locate,
}) async {
  switch (effect) {
    case modes.Effect.faceNorth:
      await map.moveCamera(const CameraUpdate.position(bearing: 0));
    case modes.Effect.centerOnPosition:
      if (await locate() case final position?) await centerOn(map, position);
  }
}

/// Moves the map's center to [place], zoom and orientation kept.
Future<void> centerOn(MapController map, Place place) =>
    map.moveCamera(CameraUpdate.position(center: place.geographic));

/// Zooms the map in by [levels], or out when they are negative.
Future<void> zoomBy(MapController map, double levels) =>
    map.moveCamera(CameraUpdate.position(zoom: map.getCamera().zoom + levels));

/// Draws the map's white at [brightness], dimming the rest with it, in
/// place: the style does not reload.
void _setBrightness(StyleController style, double brightness) {
  if (style.layers[mapLayer] case final RasterStyleLayer layer) {
    layer.brightnessMax = .literal(brightness);
  }
}
