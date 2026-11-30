import 'dart:convert';

/// A MapLibre style that draws one raster archive, the `maastokartta` as
/// the pipeline packed it, from the file at [archivePath] (ARCHITECTURE.md,
/// decisions 3 and 4: the app reads a local store and nothing else), its
/// white at [brightness].
String maastokarttaStyle({
  required String archivePath,
  required double brightness,
}) => jsonEncode({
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
      'paint': {'raster-brightness-max': brightness},
    },
  ],
});

/// The id of the map's raster layer.
const mapLayer = 'maastokartta';
