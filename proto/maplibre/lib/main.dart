import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:maplibre/maplibre.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'feature_label.dart';
import 'offline_style.dart';
import 'soft_key.dart';

/// Set by run-hot.sh with --dart-define; empty means no online map.
const mmlApiKey = String.fromEnvironment('MML_API_KEY');

/// MML's own style, with the key stripped from its URLs.
const styleAsset = 'assets/mml/backgroundmap.json';

/// Pallastunturi, the middle of the test area.
const initialCamera = CameraUpdate.position(
  center: Geographic(lon: 24.1, lat: 68.0),
  zoom: 10,
);

/// HDG-UP has no heading source yet, so it rotates to a fixed bearing.
const headingUpBearing = 45.0;

void main() {
  if (mmlApiKey.isNotEmpty) {
    // The key is the basic-auth user name; it never appears in a URL.
    MapLibreNetwork.requestHeaders = [
      RequestHeaders({
        'Authorization': 'Basic ${base64.encode(utf8.encode('$mmlApiKey:'))}',
      }, url: 'https://avoin-karttakuva.maanmittauslaitos.fi/**'),
    ];
  }
  runApp(const TbApp());
}

class TbApp extends StatelessWidget {
  const TbApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'chartta maplibre',
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        surface: Colors.black,
        onSurface: Colors.white,
      ),
      fontFamily: 'monospace',
    ),
    home: const MapPage(),
  );
}

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  MapController? _map;
  bool _headingUp = false;

  /// Extra bottom inset of the map; see [_forceResize].
  double _nudge = 0;

  /// The offline style JSON while an area is loaded, else null (online).
  String? _offlineStyle;
  double? _zoom;
  String _picked = '-';
  String _note = mmlApiKey.isEmpty ? 'NO KEY: ONLINE MAP OFF' : 'ONLINE';

  MapStyle get _style => switch (_offlineStyle) {
    final json? => MapStyle.json(json),
    null => const MapStyle.asset(styleAsset),
  };

  /// maplibre 0.4.0 on Android draws a freshly attached map at logical
  /// size on a device-pixel surface, 1/dpr of its area; only a resize sizes
  /// it right. Shrink the map by a pixel for one frame, then grow it back.
  void _forceResize() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _nudge = 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _nudge = 0);
      });
    });
  }

  Future<void> _setHeadingUp(bool headingUp) async {
    await _map?.moveCamera(
      CameraUpdate.position(bearing: headingUp ? headingUpBearing : 0),
    );
    setState(() => _headingUp = headingUp);
  }

  Future<void> _pick(MapEventClick event) async {
    final map = _map;
    if (map == null) return;
    final features = await map.queryRenderedFeatures(
      QueryGeometry.point(event.screenPoint),
    );
    setState(() => _picked = featureLabel(features));
  }

  Future<void> _toggleArea() async {
    if (_offlineStyle != null) {
      setState(() {
        _offlineStyle = null;
        _note = mmlApiKey.isEmpty ? 'NO KEY: ONLINE MAP OFF' : 'ONLINE';
      });
      return;
    }
    final area = await _findArea();
    if (area == null) return;
    final json = offlineStyle(
      await rootBundle.loadString(styleAsset),
      mbtilesPath: area.mbtiles.path,
      glyphsDir: area.glyphs.path,
    );
    setState(() {
      _offlineStyle = json;
      _note = 'OFFLINE ${p.basename(area.mbtiles.path)}';
    });
  }

  /// `area/*.mbtiles` and `area/glyphs/` under the app's external files dir,
  /// where `adb push` can put them without root.
  Future<({File mbtiles, Directory glyphs})?> _findArea() async {
    final base = await getExternalStorageDirectory();
    final dir = Directory(p.join(base?.path ?? '/', 'area'));
    final mbtiles = dir.existsSync()
        ? dir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.mbtiles'))
              .firstOrNull
        : null;
    final glyphs = Directory(p.join(dir.path, 'glyphs'));
    if (mbtiles == null || !glyphs.existsSync()) {
      setState(() => _note = 'NO AREA IN ${dir.path}');
      return null;
    }
    return (mbtiles: mbtiles, glyphs: glyphs);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      // DESIGN.md: the map fills the display; status and soft keys sit over
      // its edges.
      child: Stack(
        children: [
          Positioned.fill(
            bottom: _nudge,
            child: MapLibreMap(
              options: MapOptions(
                style: _style,
                initCamera: initialCamera,
                // DESIGN.md: pan and scale-only pinch; orientation and tilt
                // are never a gesture.
                movements: const MapMovements(rotate: false, pitch: false),
                gestures: const MapGestures(
                  doubleTap: false,
                  doubleTapDrag: false,
                  twoFingerDrag: false,
                  secondaryDrag: false,
                  scrollWheel: false,
                ),
              ),
              onMapCreated: (controller) {
                _map = controller;
                _forceResize();
              },
              onClick: _pick,
              onCameraMove: (event) =>
                  setState(() => _zoom = event.camera.zoom),
              onError: (event) =>
                  setState(() => _note = 'ERR ${event.message}'),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _StatusRow(zoom: _zoom, picked: _picked, note: _note),
          ),
          Positioned(
            right: 0,
            top: 72,
            width: 104,
            child: Column(
              children: [
                SoftKey(
                  label: 'N-UP',
                  active: !_headingUp,
                  onPressed: () => _setHeadingUp(false),
                ),
                SoftKey(
                  label: 'HDG-UP',
                  active: _headingUp,
                  onPressed: () => _setHeadingUp(true),
                ),
                SoftKey(
                  label: 'LOAD AREA',
                  active: _offlineStyle != null,
                  onPressed: _toggleArea,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Zoom, the picked feature and the attribution on one line; messages below.
class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.zoom,
    required this.picked,
    required this.note,
  });

  final double? zoom;
  final String picked;
  final String note;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: 'monospace', fontSize: 13);
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Z${zoom?.toStringAsFixed(1) ?? '-'}', style: style),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  picked,
                  style: style,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Text('© Maanmittauslaitos', style: style),
            ],
          ),
          Text(note, style: style, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
