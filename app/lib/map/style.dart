import 'dart:convert';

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
      'id': 'maastokartta',
      'type': 'raster',
      'source': 'maastokartta',
      // Dimmed, so the chrome's green reads over the map's white.
      'paint': {'raster-brightness-max': 0.7},
    },
  ],
});
