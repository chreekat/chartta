import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import 'map/store_tile_provider.dart';
import 'tiles/downloader.dart';
import 'tiles/mml.dart';
import 'tiles/test_area.dart';
import 'tiles/tile_range.dart';
import 'tiles/tile_store.dart';
import 'ui/chrome.dart';
import 'ui/soft_key.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final store = TileStore.open('${dir.path}/tiles.sqlite');
  runApp(
    CharttaApp(
      store: store,
      apiKey: MmlApiKey.fromEnvironment,
      fetcherFor: (key) => MmlWmts.maastokartta.fetcher(http.Client(), key),
    ),
  );
}

class CharttaApp extends StatelessWidget {
  const CharttaApp({
    super.key,
    required this.store,
    required this.apiKey,
    required this.fetcherFor,
    this.downloadZooms = testZooms,
  });

  final TileStore store;

  /// Looked up only when a download starts, so a missing key fails there.
  final MmlApiKey Function() apiKey;
  final TileFetcher Function(MmlApiKey) fetcherFor;
  final ZoomRange downloadZooms;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'chartta',
    color: Chrome.ink,
    debugShowCheckedModeBanner: false,
    builder: (context, _) => DefaultTextStyle(
      style: Chrome.text,
      child: MapPage(
        store: store,
        apiKey: apiKey,
        fetcherFor: fetcherFor,
        downloadZooms: downloadZooms,
      ),
    ),
  );
}

/// Which way is up on the map.
enum MapOrientation { northUp, headingUp }

/// What the `DL AREA` key is doing or last did; the label shows it.
sealed class DownloadState {
  const DownloadState();
}

class DownloadIdle extends DownloadState {
  const DownloadIdle();
}

class DownloadRunning extends DownloadState {
  const DownloadRunning(this.progress, this.cancel);
  final DownloadProgress progress;
  final Completer<void> cancel;
}

class DownloadEnded extends DownloadState {
  const DownloadEnded(this.end);
  final DownloadEnd end;
}

class DownloadNoKey extends DownloadState {
  const DownloadNoKey();
}

class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    required this.store,
    required this.apiKey,
    required this.fetcherFor,
    required this.downloadZooms,
  });

  final TileStore store;
  final MmlApiKey Function() apiKey;
  final TileFetcher Function(MmlApiKey) fetcherFor;
  final ZoomRange downloadZooms;

  /// Stand-in for a compass heading, degrees clockwise from north.
  static const double fixedHeading = 45;

  @override
  State<MapPage> createState() => MapPageState();
}

class MapPageState extends State<MapPage> {
  final controller = MapController();

  /// Makes `TileLayer` drop its cache and re-read the store.
  final _reloadTiles = StreamController<void>.broadcast();

  var _orientation = MapOrientation.northUp;
  DownloadState _download = const DownloadIdle();
  double _zoom = 10;
  late int _storeBytes = widget.store.databaseBytes();

  static final _areaBounds = LatLngBounds(
    LatLng(testArea.south, testArea.west),
    LatLng(testArea.north, testArea.east),
  );

  @override
  void dispose() {
    _reloadTiles.close();
    controller.dispose();
    super.dispose();
  }

  void _orient(MapOrientation orientation) {
    controller.rotate(switch (orientation) {
      MapOrientation.northUp => 0,
      MapOrientation.headingUp => MapPage.fixedHeading,
    });
    setState(() => _orientation = orientation);
  }

  Future<void> _downloadArea() async {
    if (_download case DownloadRunning(:final cancel)) {
      cancel.complete();
      return;
    }
    final MmlApiKey key;
    try {
      key = widget.apiKey();
    } on MissingApiKey {
      setState(() => _download = const DownloadNoKey());
      return;
    }
    final cancel = Completer<void>();
    final tiles = testArea.tilesOver(widget.downloadZooms).toList();
    setState(() {
      _download = DownloadRunning(
        DownloadProgress(done: 0, total: tiles.length, bytes: 0),
        cancel,
      );
    });
    final report =
        await Downloader(
          store: widget.store,
          fetch: widget.fetcherFor(key),
        ).run(
          tiles,
          cancel: cancel.future,
          // Redraw once per whole percent, not once per tile.
          onProgress: (p) {
            if (p.percent != _downloadPercent) {
              setState(() => _download = DownloadRunning(p, cancel));
            }
          },
        );
    if (!mounted) return;
    _reloadTiles.add(null);
    setState(() {
      _download = DownloadEnded(report.end);
      _storeBytes = widget.store.databaseBytes();
    });
  }

  int? get _downloadPercent => switch (_download) {
    DownloadRunning(:final progress) => progress.percent,
    _ => null,
  };

  String get _downloadLabel => switch (_download) {
    DownloadIdle() => 'DL AREA',
    DownloadRunning(:final progress) =>
      'DL ${progress.percent.toString().padLeft(2)}%',
    DownloadNoKey() => 'NO KEY',
    DownloadEnded(end: DownloadComplete()) => 'DL DONE',
    DownloadEnded(end: DownloadCancelled()) => 'DL STOP',
    DownloadEnded(end: DownloadStopped(:final statusCode)) => 'DL $statusCode',
    DownloadEnded(end: DownloadFailed()) => 'DL FAIL',
  };

  String get _headingLabel => switch (_orientation) {
    MapOrientation.northUp => 'N-UP',
    MapOrientation.headingUp =>
      'HDG ${MapPage.fixedHeading.round().toString().padLeft(3, '0')}',
  };

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Chrome.paper,
    child: SafeArea(
      child: Column(
        children: [
          _statusRow(),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _map()),
                _rightColumn(),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _statusRow() => Container(
    height: 32,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    alignment: Alignment.centerLeft,
    child: Row(
      children: [
        Text('Z${_zoom.toStringAsFixed(1)}'),
        const SizedBox(width: 12),
        Text(_headingLabel),
        const SizedBox(width: 12),
        Text('${(_storeBytes / 1e6).toStringAsFixed(1)}MB'),
        const Spacer(),
        const Text('© Maanmittauslaitos', style: TextStyle(fontSize: 11)),
      ],
    ),
  );

  Widget _map() => FlutterMap(
    mapController: controller,
    options: MapOptions(
      initialCenter: _areaBounds.center,
      initialZoom: _zoom,
      minZoom: testZooms.min.toDouble(),
      maxZoom: testZooms.max + 2,
      cameraConstraint: CameraConstraint.containCenter(bounds: _areaBounds),
      backgroundColor: Chrome.dim,
      interactionOptions: InteractionOptions(
        // DESIGN.md's table: drag pans, pinch zooms about its centre.
        // pinchMove is what anchors the zoom to the pinch; see README.md.
        flags:
            InteractiveFlag.drag |
            InteractiveFlag.pinchZoom |
            InteractiveFlag.pinchMove,
        cursorKeyboardRotationOptions: CursorKeyboardRotationOptions.disabled(),
      ),
      onPositionChanged: (camera, _) {
        if (camera.zoom != _zoom) setState(() => _zoom = camera.zoom);
      },
    ),
    children: [
      TileLayer(
        tileProvider: StoreTileProvider(widget.store),
        minNativeZoom: testZooms.min,
        maxNativeZoom: testZooms.max,
        tileDisplay: const TileDisplay.instantaneous(),
        reset: _reloadTiles.stream,
      ),
    ],
  );

  Widget _rightColumn() => Column(
    children: [
      SoftKey(
        label: 'N-UP',
        state: _orientation == MapOrientation.northUp
            ? KeyState.active
            : KeyState.inactive,
        onPressed: () => _orient(MapOrientation.northUp),
      ),
      SoftKey(
        label: 'HDG-UP',
        state: _orientation == MapOrientation.headingUp
            ? KeyState.active
            : KeyState.inactive,
        onPressed: () => _orient(MapOrientation.headingUp),
      ),
      SoftKey(
        label: _downloadLabel,
        state: _download is DownloadRunning
            ? KeyState.active
            : KeyState.inactive,
        onPressed: _downloadArea,
      ),
    ],
  );
}
