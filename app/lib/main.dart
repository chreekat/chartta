import 'dart:io';

import 'package:flutter/material.dart' hide Action;
import 'package:maplibre/maplibre.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'location/gps.dart';
import 'map/map_view.dart';
import 'modes/mode.dart';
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
    home: const MapPage(locate: phonePosition),
  );
}

class MapPage extends StatefulWidget {
  const MapPage({required this.locate, super.key});

  final Locate locate;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  Mode _mode = const MapMode();
  MapController? _map;

  /// The archive's path once looked up; the empty string while unknown.
  late final Future<String> _archivePath = _findArchive();

  /// `maastokartta.pmtiles` in the app's external files directory, where
  /// `adb push` can write without root.
  Future<String> _findArchive() async {
    final dir = await getExternalStorageDirectory();
    return p.join(dir?.path ?? '/', 'maastokartta.pmtiles');
  }

  void _press(int index) => _send(actionOf(_mode, index));

  /// Steps the mode by [action] and performs the effect it asks for; the
  /// effect's follow-up action is sent when the effect ends, however it
  /// ends.
  void _send(Action action) {
    final (mode, effect) = step(_mode, action);
    setState(() => _mode = mode);
    final map = _map;
    if (effect == null || map == null) return;
    perform(map, widget.locate, effect).whenComplete(() {
      final next = after(effect);
      if (next != null && mounted) _send(next);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
            map: MapView(
              archivePath: path,
              orientation: switch (_mode) {
                MapMode(:final orientation) => orientation,
              },
              onMapCreated: (controller) => _map = controller,
            ),
            onKey: _press,
          );
        },
      ),
    ),
  );
}
