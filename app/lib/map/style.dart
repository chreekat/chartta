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

/// The font every label of [osmStyle] is drawn in, by the name of the
/// directory its glyphs are under; see installGlyphs.
const labelFont = 'NotoSansRegular';

/// A MapLibre style that draws the OpenStreetMap archive at [archivePath],
/// vector tiles in Protomaps' schema as the pipeline cuts them, its
/// labels from the glyphs under [glyphsDir], its colors at [brightness];
/// outside the archive, black.
String osmStyle({
  required String archivePath,
  required String glyphsDir,
  required double brightness,
}) => jsonEncode({
  'version': 8,
  'glyphs': 'file://$glyphsDir/{fontstack}/{range}.pbf',
  'sources': {
    osmSource: {
      'type': 'vector',
      'url': 'pmtiles://file://$archivePath',
      'attribution': '© OpenStreetMap',
    },
  },
  'layers': [
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': '#000000'},
    },
    for (final (:layer, :colors) in osmLayers)
      {
        ...layer,
        'source': osmSource,
        'paint': {
          ...?layer['paint'] as Map<String, Object?>?,
          for (final MapEntry(key: property, value: rgb) in colors.entries)
            property: colorText(dimmed(rgb, brightness)),
        },
      },
  ],
});

/// The id of [osmStyle]'s source.
const osmSource = 'osm';

/// [rgb], 0xRRGGBB, with each channel scaled by [brightness].
int dimmed(int rgb, double brightness) {
  int channel(int shift) => ((rgb >> shift & 0xff) * brightness).round();
  return channel(16) << 16 | channel(8) << 8 | channel(0);
}

/// [rgb], 0xRRGGBB, as a CSS color.
String colorText(int rgb) => '#${rgb.toRadixString(16).padLeft(6, '0')}';

/// A layer of [osmStyle]: the MapLibre layer without its source, and the
/// paint properties that are colors, each as 0xRRGGBB at full brightness.
typedef OsmLayer = ({Map<String, Object?> layer, Map<String, int> colors});

/// A filter for features of [layer] whose kind is one of [kinds].
Map<String, Object?> _ofKind(String layer, List<String> kinds) => {
  'source-layer': layer,
  'filter': [
    'in',
    ['get', 'kind'],
    ['literal', kinds],
  ],
};

/// A filter for path features whose kind_detail is one of [details].
Map<String, Object?> _paths(List<String> details) => {
  'source-layer': 'roads',
  'filter': [
    'all',
    [
      '==',
      ['get', 'kind'],
      'path',
    ],
    [
      'in',
      ['get', 'kind_detail'],
      ['literal', details],
    ],
  ],
};

/// A line [width] pixels wide at zoom 14, doubling every two zooms.
List<Object?> _width(double width) => [
  'interpolate',
  ['exponential', 1.4],
  ['zoom'],
  10,
  width / 4,
  14,
  width,
  18,
  width * 4,
];

/// [osmStyle]'s layers, bottom up: land and its cover, water, ways, then
/// labels. Ways a walker takes are drawn dashed, in strong colors.
final List<OsmLayer> osmLayers = [
  (
    layer: {
      'id': 'earth',
      'type': 'fill',
      ..._ofKind('earth', ['earth']),
    },
    colors: {'fill-color': 0xf4f1e8},
  ),
  for (final (id, kinds, rgb) in [
    ('farmland', ['farmland', 'farmyard', 'orchard'], 0xefe9d4),
    ('grass', ['grass', 'grassland', 'meadow', 'park', 'heath'], 0xe2ecc8),
    ('scrub', ['scrub'], 0xd3dfb3),
    ('wood', ['wood', 'forest'], 0xbcd5a0),
    ('wetland', ['wetland', 'marsh', 'bog'], 0xcfe0dc),
    ('rock', ['bare_rock', 'scree', 'sand', 'beach'], 0xdcd7ce),
    ('built', ['residential', 'industrial', 'commercial'], 0xe2ddd6),
  ])
    (
      layer: {'id': id, 'type': 'fill', ..._ofKind('landuse', kinds)},
      colors: {'fill-color': rgb},
    ),
  (
    layer: {
      'id': 'military',
      'type': 'line',
      ..._ofKind('landuse', ['military']),
      'paint': {
        'line-width': 2,
        'line-dasharray': [3, 2],
      },
    },
    colors: {'line-color': 0xc0392b},
  ),
  (
    layer: {
      'id': 'water',
      'type': 'fill',
      'source-layer': 'water',
      'filter': [
        '==',
        ['geometry-type'],
        'Polygon',
      ],
    },
    colors: {'fill-color': 0xa9cde3},
  ),
  (
    layer: {
      'id': 'waterway',
      'type': 'line',
      'source-layer': 'water',
      'filter': [
        '==',
        ['geometry-type'],
        'LineString',
      ],
      'paint': {'line-width': _width(1.2)},
    },
    colors: {'line-color': 0x6aa6cc},
  ),
  (
    layer: {
      'id': 'cliff',
      'type': 'line',
      ..._ofKind('earth', ['cliff']),
      'paint': {'line-width': 1.5},
    },
    colors: {'line-color': 0x6b5d4f},
  ),
  (
    layer: {
      'id': 'building',
      'type': 'fill',
      'source-layer': 'buildings',
      'minzoom': 13,
    },
    colors: {'fill-color': 0xb8b0a8},
  ),
  (
    layer: {
      'id': 'minor_road',
      'type': 'line',
      ..._ofKind('roads', ['minor_road', 'other']),
      'paint': {'line-width': _width(1.5)},
    },
    colors: {'line-color': 0x9a9a9a},
  ),
  (
    layer: {
      'id': 'major_road',
      'type': 'line',
      ..._ofKind('roads', ['major_road', 'highway']),
      'paint': {'line-width': _width(2.5)},
    },
    colors: {'line-color': 0xd08a30},
  ),
  (
    layer: {
      'id': 'rail',
      'type': 'line',
      ..._ofKind('roads', ['rail']),
      'paint': {'line-width': _width(1.5)},
    },
    colors: {'line-color': 0x555555},
  ),
  (
    layer: {
      'id': 'track',
      'type': 'line',
      ..._paths(['track']),
      'paint': {
        'line-width': _width(1.5),
        'line-dasharray': [4, 2],
      },
    },
    colors: {'line-color': 0x8a6a3a},
  ),
  (
    layer: {
      'id': 'footpath',
      'type': 'line',
      ..._paths(['path', 'footway', 'bridleway', 'steps', 'cycleway']),
      'paint': {
        'line-width': _width(1.5),
        'line-dasharray': [2, 1.5],
      },
    },
    colors: {'line-color': 0xb03a2e},
  ),
  (
    layer: {
      'id': 'peak',
      'type': 'symbol',
      ..._ofKind('pois', ['peak']),
      'minzoom': 12,
      'layout': {
        'text-field': ['get', 'name'],
        'text-font': [labelFont],
        'text-size': 12,
      },
      'paint': {'text-halo-width': 1.5},
    },
    colors: {'text-color': 0x5a4632, 'text-halo-color': 0xffffff},
  ),
  (
    layer: {
      'id': 'place',
      'type': 'symbol',
      'source-layer': 'places',
      'layout': {
        'text-field': ['get', 'name'],
        'text-font': [labelFont],
        'text-size': [
          'match',
          ['get', 'kind'],
          'locality',
          12,
          16,
        ],
      },
      'paint': {'text-halo-width': 1.5},
    },
    colors: {'text-color': 0x222222, 'text-halo-color': 0xffffff},
  ),
];
