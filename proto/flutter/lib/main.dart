import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() => runApp(const CharttaApp());

class CharttaApp extends StatelessWidget {
  const CharttaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'chartta',
    theme: ThemeData(colorSchemeSeed: Colors.brown),
    home: const MapPage(),
  );
}

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  static const markerKey = Key('you-are-here');

  /// The map's own coordinate space (the SVG viewBox).
  static const mapSize = Size(360, 640);

  /// Where "you" are, in map coordinates: on the trail between hut and summit.
  static const youAreHere = Offset(190, 220);

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  bool _showMarker = false;

  @override
  Widget build(BuildContext context) {
    const markerSize = 36.0;
    return Scaffold(
      appBar: AppBar(title: const Text('chartta')),
      body: Center(
        // Lay out in map coordinates, then scale the whole sheet to fit.
        child: FittedBox(
          child: SizedBox.fromSize(
            size: MapPage.mapSize,
            child: Stack(
              children: [
                SvgPicture.asset('assets/fakemap.svg'),
                if (_showMarker)
                  Positioned(
                    // The pin's tip is at the bottom centre of its glyph.
                    left: MapPage.youAreHere.dx - markerSize / 2,
                    top: MapPage.youAreHere.dy - markerSize,
                    child: const Icon(
                      Icons.location_on,
                      key: MapPage.markerKey,
                      size: markerSize,
                      color: Colors.blue,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => setState(() => _showMarker = !_showMarker),
        icon: Icon(_showMarker ? Icons.location_off : Icons.my_location),
        label: Text(_showMarker ? 'Hide me' : 'Where am I?'),
      ),
    );
  }
}
