import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';

import '../tracking/tracking.dart';
import '../geo/geo.dart';
import '../modes/mode.dart' as modes;
import '../points/waypoint.dart';
import '../ui/label_text.dart';
import '../ui/ownship_mark.dart';
import '../ui/route_chevron.dart';
import '../ui/waypoint_mark.dart';
import 'archive.dart';
import 'fit.dart';
import 'geographic.dart';
import 'route_marks.dart';
import 'sheets.dart';
import 'style.dart';

/// Pallastunturi, the middle of the first test area.
const _initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// The contours of a sheet, by their archive's path and deepest zoom.
typedef DrawnContours = ({String path, int deepest});

/// A sheet to draw: its map archive's path and what it holds, and the contours
/// to draw on it, if any.
typedef DrawnSheet = ({String path, MapKind kind, DrawnContours? contours});

/// The map, drawn by MapLibre from the [sheets], the finer over the coarser,
/// its labels from the glyphs under [glyphsDir], turned as
/// [orientation] says, with [waypoints] on it and the [route] through them
/// as a line, the phone at [here], and a direct route from it to
/// [direct]. Only these gestures, every other one doing nothing:
/// pan, scale-only pinch, the rotation gesture
/// while the orientation is free, and, when [tap] is set, a tap sending
/// where it touched to [onTap]. While [drag] selects, a one-finger drag
/// draws a box instead of moving the map, and sends the waypoints in it to
/// [onBox] as they change. The waypoints at the indexes [highlighted] have their labels
/// in inverse video. The map's white is drawn at [brightness].
class MapView extends StatefulWidget {
  const MapView({
    required this.sheets,
    required this.glyphsDir,
    required this.brightness,
    required this.here,
    required this.hereFreshness,
    required this.accuracyM,
    required this.orientation,
    required this.waypoints,
    required this.route,
    required this.direct,
    required this.highlighted,
    required this.tap,
    required this.onTap,
    required this.drag,
    required this.onBox,
    required this.onMapCreated,
    required this.onScale,
    required this.centering,
    this.preview,
    this.camera,
    this.onCameraRest,
    this.onSight,
    super.key,
  });

  /// Where the map's camera starts: its center, zoom and bearing; a fixed
  /// start when null.
  final ({Place center, double zoom, double bearing})? camera;

  /// The camera each time the map comes to rest, but not while a preview
  /// holds it.
  final void Function(({Place center, double zoom, double bearing}) camera)?
  onCameraRest;

  /// What the map shows, each time it comes to rest and at first.
  final void Function(MapSight sight)? onSight;

  /// The waypoints a preview shows, north up, as large as they fit with
  /// their labels inside the map inset by its padding; see
  /// _MapViewState._syncPreview.
  final ({List<Waypoint> points, EdgeInsets padding})? preview;

  /// What to draw of each sheet.
  final Map<Sheet, DrawnSheet> sheets;
  final String glyphsDir;
  final double brightness;

  /// The phone's position, if known.
  final Place? here;

  /// Whether [here] is current.
  final Freshness hereFreshness;

  /// The radius, in meters, the phone is likely within of [here], drawn
  /// as a faint disc around it; none when null.
  final double? accuracyM;
  final modes.MapOrientation orientation;
  final List<Waypoint> waypoints;

  /// The current route's waypoints, in order; the TSD draws no other
  /// route.
  final List<Waypoint> route;

  /// The waypoint a direct route goes to, if one is set.
  final Waypoint? direct;
  final Set<int> highlighted;
  final modes.MapTap? tap;

  /// Where a tap touched, on the map and on the screen.
  final void Function(Place position, Offset screen) onTap;
  final modes.MapDrag drag;

  /// The indexes of the waypoints a selecting drag boxed.
  final void Function(Set<int> indexes) onBox;
  final void Function(MapController controller) onMapCreated;

  /// The map's scale at the display's center, in meters per logical
  /// pixel, each time it changes.
  final void Function(double metersPerPixel) onScale;

  /// Whether the map follows the phone's position (the crosshairs). While it does,
  /// gestures never move it off its center; see _MapViewState._move.
  final modes.Centering centering;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  /// The style, fixed for the map's life: a new one would reload it.
  late final _style = MapStyle.json(emptyStyle(glyphsDir: widget.glyphsDir));

  StyleController? _loaded;

  /// The archive each sheet on the map is drawn from.
  final _drawn = <Sheet, String>{};

  /// Draws the sheets [MapView.sheets] names on [style], and no others.
  void _syncSheets(StyleController style) {
    for (final MapEntry(key: sheet, value: path) in [..._drawn.entries]) {
      if (widget.sheets[sheet]?.path == path) continue;
      _removeSource(style, sheetPath(sheet));
      if (_contoured.remove(sheet) != null) {
        _removeSource(style, contourSource(sheetPath(sheet)));
      }
      _drawn.remove(sheet);
    }
    for (final MapEntry(key: sheet, value: (:path, :kind, contours: _))
        in widget.sheets.entries) {
      if (_drawn.containsKey(sheet)) continue;
      _addSheet(style, sheet, path, kind, widget.brightness);
      _drawn[sheet] = path;
    }
    _syncContours(style);
  }

  /// The archive each sheet's contours on the map are drawn from.
  final _contoured = <Sheet, String>{};

  /// Draws the contours [MapView.sheets] names on [style], and no others. The
  /// sheets themselves are drawn; a raster map has contours of its own.
  void _syncContours(StyleController style) {
    final wanted = {
      for (final MapEntry(key: sheet, value: (path: _, :kind, :contours))
          in widget.sheets.entries)
        if (contours != null && kind == MapKind.vector) sheet: contours,
    };
    for (final MapEntry(key: sheet, value: path) in [..._contoured.entries]) {
      if (wanted[sheet]?.path == path) continue;
      _removeSource(style, contourSource(sheetPath(sheet)));
      _contoured.remove(sheet);
    }
    for (final MapEntry(key: sheet, value: contours) in wanted.entries) {
      if (_contoured.containsKey(sheet)) continue;
      _addContours(style, sheet, contours, widget.brightness);
      _contoured[sheet] = contours.path;
    }
  }

  MapController? _controller;

  /// Where each finger on the map last was.
  final _pointers = <int, Offset>{};

  /// The zoom and bearing the fingers have taken the map to, from the
  /// camera's when they last changed; the camera itself lags behind them.
  double? _zoom;
  double? _bearing;

  /// The corners a selecting drag's box runs between, while one draws it.
  (Offset, Offset)? _box;

  /// A finger landed or lifted: the fingers start over from the camera.
  void _fingers(void Function() change) {
    change();
    _zoom = null;
    _bearing = null;
  }

  /// A lone finger landing starts a selecting drag's box; a second one
  /// drops it, the fingers pinching instead.
  void _down(PointerDownEvent event) {
    _fingers(() => _pointers[event.pointer] = event.localPosition);
    setState(() {
      _box = widget.drag == modes.MapDrag.select && _pointers.length == 1
          ? (event.localPosition, event.localPosition)
          : null;
    });
  }

  /// A lifted finger ends the box.
  void _up(PointerEvent event) {
    _fingers(() => _pointers.remove(event.pointer));
    if (_box != null) setState(() => _box = null);
  }

  /// The box stretched to [end], selecting the waypoints in it as it goes,
  /// once it is more than a tap.
  void _stretch(Offset start, Offset end) {
    setState(() => _box = (start, end));
    final map = _controller;
    if (map == null || (end - start).distance < kTouchSlop) return;
    final rect = Rect.fromPoints(start, end);
    final screen = map.toScreenLocations([
      for (final waypoint in widget.waypoints) waypoint.position.geographic,
    ]);
    final boxed = {
      for (final (i, waypoint) in widget.waypoints.indexed)
        if (rect.contains(screen[i])) waypoint.index,
    };
    if (boxed.length != widget.highlighted.length ||
        !boxed.containsAll(widget.highlighted)) {
      widget.onBox(boxed);
    }
  }

  /// While the map follows the position, moves it about its center only,
  /// so it never leaves the position: a lone finger turns it by the angle
  /// it sweeps around the center, while the orientation is free; two
  /// fingers zoom it by how far they spread or close.
  void _move(PointerMoveEvent event) {
    final last = _pointers[event.pointer];
    final before = Map.of(_pointers);
    _pointers[event.pointer] = event.localPosition;
    if (_box case (final start, _)) {
      _stretch(start, event.localPosition);
      return;
    }
    final map = _controller;
    final box = context.findRenderObject();
    if (last == null ||
        map == null ||
        box is! RenderBox ||
        widget.centering != modes.Centering.following) {
      return;
    }
    final camera = map.getCamera();
    switch (_pointers.length) {
      case 1 when widget.orientation == modes.MapOrientation.free:
        final center = box.size.center(Offset.zero);
        final swept =
            (event.localPosition - center).direction -
            (last - center).direction;
        // Unwrapped across the angle's jump at ±π.
        final turn = (swept + 3 * pi) % (2 * pi) - pi;
        final bearing = (_bearing ?? camera.bearing) - turn * 180 / pi;
        _bearing = bearing;
        map.moveCamera(CameraUpdate.position(bearing: bearing));
      case 2:
        double spread(Map<int, Offset> fingers) =>
            (fingers.values.first - fingers.values.last).distance;
        final from = spread(before);
        if (from == 0) return;
        final zoom =
            (_zoom ?? camera.zoom) + log(spread(_pointers) / from) / ln2;
        _zoom = zoom;
        map.moveCamera(CameraUpdate.position(zoom: zoom));
    }
  }

  void _reportSight() {
    final map = _controller;
    if (map == null) return;
    final camera = map.getCamera();
    final bounds = map.getVisibleBounds();
    widget.onSight?.call((
      zoom: camera.zoom,
      center: camera.center.place,
      northWest: Place(lat: bounds.north, lon: bounds.west),
      southEast: Place(
        lat: bounds.south,
        lon: bounds.east + (bounds.east < bounds.west ? 360 : 0),
      ),
    ));
  }

  void _reportScale(Geographic center) {
    if (_controller case final map?) {
      widget.onScale(map.getMetersPerPixelAtLatitude(center.lat));
    }
  }

  /// The camera from before a preview, while one shows.
  CameraPosition? _beforePreview;

  /// Fits the camera to a preview that is new or changed since [old], and
  /// puts it back as it was once the preview ends.
  void _syncPreview(MapView old) {
    final map = _controller;
    if (map == null) return;
    final preview = widget.preview;
    if (preview == null) {
      if (_beforePreview case final camera?) {
        map.moveCamera(
          CameraUpdate.position(
            center: camera.center,
            zoom: camera.zoom,
            bearing: camera.bearing,
            padding: camera.padding,
          ),
        );
        _beforePreview = null;
      }
      return;
    }
    if (old.preview case final was?
        when was.padding == preview.padding &&
            listEquals(was.points, preview.points)) {
      return;
    }
    _beforePreview ??= map.getCamera();
    final box = context.findRenderObject();
    if (preview.points.isEmpty || box is! RenderBox) return;
    final window = preview.padding.deflateSize(box.size);
    final fit = fitMarks(
      [for (final point in preview.points) _markOf(point)],
      width: window.width,
      height: window.height,
    );
    map.moveCamera(
      CameraUpdate.position(
        center: fit.center.geographic,
        zoom: fit.zoom,
        bearing: 0,
        padding: preview.padding,
      ),
    );
  }

  /// How far [point]'s symbol and label reach around it on the map.
  Mark _markOf(Waypoint point) {
    final scheme = Theme.of(context).colorScheme;
    final symbol = WaypointMark.symbolSizeOf(point.type) / 2;
    final label = TextPainter(
      text: TextSpan(
        text: point.mapText,
        style: labelText(ink: scheme.onSurface, paper: scheme.surface),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final half = max(symbol, label.height / 2);
    final mark = (
      at: point.position,
      // See WaypointLabel's padding.
      left: symbol + 2 + label.width,
      right: symbol,
      up: half,
      down: half,
    );
    label.dispose();
    return mark;
  }

  @override
  void didUpdateWidget(MapView old) {
    super.didUpdateWidget(old);
    _syncPreview(old);
    if (_loaded case final style?) {
      _syncSheets(style);
      if (widget.brightness != old.brightness) {
        _setBrightness(style, widget.sheets, widget.brightness);
      }
    }
  }

  /// The chrome's ink at [intensity].
  Color _inkAt(LineIntensity intensity) =>
      Theme.of(context).colorScheme.onSurface
          .withValues(alpha: intensity.alpha);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: Stack(
      children: [
        MapLibreMap(
          options: MapOptions(
            style: _style,
            initCamera: switch (widget.camera) {
              (:final center, :final zoom, :final bearing) =>
                CameraUpdate.position(
                  center: center.geographic,
                  zoom: zoom,
                  bearing: bearing,
                ),
              null => _initialCamera,
            },
            // While following, the map moves only about its center; see
            // _move.
            movements: switch (widget.centering) {
              // A selecting drag draws its box rather than panning.
              modes.Centering.free => MapMovements(
                pan: widget.drag == modes.MapDrag.move,
                rotate: widget.orientation == modes.MapOrientation.free,
                pitch: false,
              ),
              modes.Centering.following => const MapMovements.none(),
            },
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
          onCameraMoveEnd: (event) {
            _reportSight();
            if (widget.preview != null || _beforePreview != null) return;
            final camera = event.camera;
            widget.onCameraRest?.call((
              center: camera.center.place,
              zoom: camera.zoom,
              bearing: camera.bearing,
            ));
          },
          onStyleLoaded: (style) {
            if (_controller case final map?) {
              _reportScale(map.getCamera().center);
            }
            _loaded = style;
            _drawn.clear();
            _contoured.clear();
            _syncSheets(style);
            _setBrightness(style, widget.sheets, widget.brightness);
            _reportSight();
          },
          onClick: switch (widget.tap) {
            modes.MapTap() => (event) => widget.onTap(
              event.point.place,
              event.screenPoint,
            ),
            null => null,
          },
          layers: [
            if ((widget.here, widget.accuracyM) case (
              final here?,
              final meters?,
            ))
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
                outlineColor: .literal(
                  OwnshipSymbol.blue.withValues(alpha: 0.6),
                ),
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
                color: .literal(_inkAt(routeIntensity(widget.direct?.index))),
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
                // Which way the route runs.
                for (final (:at, :heading) in legChevrons([
                  for (final waypoint in widget.route) waypoint.position,
                ]))
                  Marker(
                    point: at.geographic,
                    size: const Size.square(RouteChevron.size),
                    rotate: true,
                    child: Transform.rotate(
                      angle: heading,
                      child: RouteChevron(
                        ink: _inkAt(routeIntensity(widget.direct?.index)),
                      ),
                    ),
                  ),
                for (final waypoint in widget.waypoints) ...[
                  Marker(
                    point: waypoint.position.geographic,
                    size: Size.square(WaypointMark.symbolSizeOf(waypoint.type)),
                    child: WaypointSymbol(type: waypoint.type),
                  ),
                  Marker(
                    point: waypoint.position.geographic,
                    size: WaypointMark.labelSize,
                    // The label's right edge at the point, clear of the
                    // symbol, as on the TSD.
                    alignment: Alignment.centerRight,
                    child: WaypointLabel(
                      text: waypoint.mapText,
                      type: waypoint.type,
                      display: widget.highlighted.contains(waypoint.index)
                          ? modes.KeyDisplay.inverse
                          : modes.KeyDisplay.plain,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        if (_box case (final start, final end))
          Positioned.fromRect(
            rect: Rect.fromPoints(start, end),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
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

/// Zooms the map in by [levels], or out when they are negative, about
/// its center.
Future<void> zoomBy(MapController map, double levels) =>
    map.moveCamera(CameraUpdate.position(zoom: map.getCamera().zoom + levels));

/// Draws [sheet], of [kind], from the archive at [path], at [brightness].
void _addSheet(
  StyleController style,
  Sheet sheet,
  String path,
  MapKind kind,
  double brightness,
) {
  final source = sheetPath(sheet);
  final url = archiveUrl(path);
  style.sources.add(switch (kind) {
    MapKind.raster => RasterSource.url(id: source, url: url, tileSize: 256),
    MapKind.vector => VectorSource.url(id: source, url: url),
  });
  final layers = switch (kind) {
    MapKind.raster => [rasterLayer(source, brightness: brightness)],
    MapKind.vector => vectorLayers(source, brightness: brightness),
  };
  for (final layer in layers) {
    style.layers.add(
      StyleLayer.fromJson(layer),
      belowLayerId: topOfSheets(sheet.zoom),
    );
  }
}

/// Draws [contours] on [sheet], whose vector map is drawn, at [brightness].
void _addContours(
  StyleController style,
  Sheet sheet,
  DrawnContours contours,
  double brightness,
) {
  final map = sheetPath(sheet);
  final source = contourSource(map);
  style.sources.add(
    VectorSource.url(
      id: source,
      url: archiveUrl(contours.path),
      maxZoom: contours.deepest.toDouble(),
    ),
  );
  for (final layer in contourLayersOf(source, brightness: brightness)) {
    style.layers.add(
      StyleLayer.fromJson(layer),
      belowLayerId: aboveContours(map),
    );
  }
}

/// Takes [source] off the map, with the layers that draw it.
void _removeSource(StyleController style, String source) {
  final layers = [
    for (final layer in style.layers)
      if (layer is StyleLayerWithSource && layer.sourceId == source) layer.id,
  ];
  for (final id in layers) {
    style.layers.remove(id);
  }
  style.sources.remove(source);
}

/// Draws the [sheets]' white at [brightness], dimming the
/// rest with it, in place: the style does not reload.
void _setBrightness(
  StyleController style,
  Map<Sheet, DrawnSheet> sheets,
  double brightness,
) {
  for (final MapEntry(key: sheet, value: (path: _, :kind, contours: _))
      in sheets.entries) {
    final source = sheetPath(sheet);
    switch (kind) {
      case MapKind.raster:
        if (style.layers[source] case final RasterStyleLayer layer) {
          layer.brightnessMax = .literal(brightness);
        }
      case MapKind.vector:
        for (final (id, colors) in [
          for (final (:layer, :colors) in osmLayers)
            (layerId(source, layer), colors),
          for (final (:layer, :colors) in contourLayers)
            (layerId(contourSource(source), layer), colors),
        ]) {
          final drawn = style.layers[id];
          for (final MapEntry(key: property, value: rgb) in colors.entries) {
            final color = Expression<Color>.literal(
              Color(0xff000000 | dimmed(rgb, brightness)),
            );
            switch ((drawn, property)) {
              case (final FillStyleLayer fill, 'fill-color'):
                fill.color = color;
              case (final LineStyleLayer line, 'line-color'):
                line.color = color;
              case (final SymbolStyleLayer symbol, 'text-color'):
                symbol.textColor = color;
              case (final SymbolStyleLayer symbol, 'text-halo-color'):
                symbol.textHaloColor = color;
            }
          }
        }
    }
  }
}
