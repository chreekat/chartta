import 'dart:io';

import 'package:flutter/material.dart' hide Action;
import 'package:maplibre/maplibre.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'map/map_view.dart';
import 'modes/mode.dart';
import 'points/waypoint.dart';
import 'ui/shell.dart';

/// The AH-64D's MPD symbology green (DESIGN.md, Visual).
const mpdGreen = Color(0xFF33FF33);

void main() => runApp(const CharttaApp());

class CharttaApp extends StatelessWidget {
  const CharttaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'chartta',
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        surface: Colors.black,
        onSurface: mpdGreen,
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
  Mode _mode = const MapMode();
  MapController? _map;
  List<Waypoint> _waypoints = const [];

  /// The archive's path, once the app's files directory is known.
  late final Future<String> _archivePath = _findArchive();

  /// `maastokartta.pmtiles` in the app's external files directory, where
  /// `adb push` can write without root.
  Future<String> _findArchive() async {
    final dir = await getExternalStorageDirectory();
    return p.join(dir?.path ?? '/', 'maastokartta.pmtiles');
  }

  void _update((Mode, List<Waypoint>) next) => setState(() {
    final (mode, waypoints) = next;
    _mode = mode;
    _waypoints = waypoints;
  });

  /// Steps the mode by [action] and performs the effect it asks for.
  void _send(Action action) {
    final (mode, effect) = step(_mode, action);
    setState(() => _mode = mode);
    if (effect != null) _run(effect);
  }

  /// Performs [effect], then sends its follow-up action however it ended:
  /// done, failed, or skipped for want of a map.
  Future<void> _run(Effect effect) async {
    final map = _map;
    try {
      if (map != null) await perform(map, effect);
    } catch (exception, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: exception, stack: stack),
      );
    }
    final next = after(effect);
    if (next != null && mounted) _send(next);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    // The keyboard covers the map; the shell lifts the status window clear.
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      child: FutureBuilder(
        future: _archivePath,
        builder: (context, snapshot) {
          final path = snapshot.data;
          if (path == null) return const SizedBox.expand();
          if (!File(path).existsSync()) {
            return Center(child: Text('NO MAP AT $path'));
          }
          return Shell(
            mode: _mode,
            status: status(_mode, _waypoints),
            map: MapView(
              archivePath: path,
              orientation: switch (_mode) {
                MapMode(:final orientation) => orientation,
              },
              waypoints: _waypoints,
              drop: armedDrop(_mode),
              onDrop: (position) => _update(drop(_mode, _waypoints, position)),
              onMapCreated: (controller) => _map = controller,
            ),
            onKey: _send,
            onZoom: (levels) {
              if (_map case final map?) zoomBy(map, levels);
            },
            onFreeText: (text) =>
                _update(enterFreeText(_mode, _waypoints, text)),
          );
        },
      ),
    ),
  );
}
