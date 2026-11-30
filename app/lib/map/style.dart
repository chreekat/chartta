import 'dart:convert';

import '../modes/mode.dart' show initialBrightness;

/// A MapLibre style that draws one raster archive, the `maastokartta` as
/// the pipeline packed it, from the file at [archivePath] (ARCHITECTURE.md,
/// decisions 3 and 4: the app reads a local store and nothing else).
String maastokarttaStyle({required String archivePath}) => jsonEncode({
  'version': 8,
  'sources': {
    'maastokartta': {
      'type': 'raster',
      'url': 'pmtiles://file://$archivePath',
      'tileSize': 256,
      'attribution': '© Maanmittauslaitos',
    },
  },
  'layers': [
    {
      'id': mapLayer,
      'type': 'raster',
      'source': 'maastokartta',
      // See setBrightness for changes after the style loads.
      'paint': {'raster-brightness-max': initialBrightness},
    },
  ],
});

/// The id of the map's raster layer.
const mapLayer = 'maastokartta';
