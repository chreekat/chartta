import 'dart:convert';

import 'archive.dart';
import 'sheets.dart';

/// The URL MapLibre reads the archive at [path] by.
String archiveUrl(String path) => 'pmtiles://file://$path';

/// The source of the archive at [path], holding [tiles]. MapLibre enlarges the
/// tiles of the deepest zoom past it, where the source names it.
Map<String, Object?> archiveSource(String path, MapTiles tiles) => {
  'url': archiveUrl(path),
  'minzoom': tiles.minZoom,
  'maxzoom': tiles.maxZoom,
  ...switch (tiles.kind) {
    MapKind.raster => {'type': 'raster', 'tileSize': 256},
    MapKind.vector => {'type': 'vector'},
  },
};

/// The layer that draws the raster source [source], the `maastokartta` as
/// the pipeline packed it, its white at [brightness]. Its id is the source's.
Map<String, Object?> rasterLayer(String source, {required double brightness}) =>
    {
      'id': source,
      'type': 'raster',
      'source': source,
      'paint': {'raster-brightness-max': brightness},
    };

/// The layers that draw the vector source [source], OpenStreetMap in
/// Protomaps' schema as the pipeline cuts it, its colors at [brightness].
List<Map<String, Object?>> vectorLayers(
  String source, {
  required double brightness,
}) => _drawing(osmLayers, source, brightness: brightness);

/// The layers that draw the contours in the vector source [source], as the
/// pipeline traces them, their colors at [brightness].
List<Map<String, Object?>> contourLayersOf(
  String source, {
  required double brightness,
}) => _drawing(contourLayers, source, brightness: brightness);

/// [layers] drawing [source], their colors at [brightness].
List<Map<String, Object?>> _drawing(
  List<OsmLayer> layers,
  String source, {
  required double brightness,
}) => [
  for (final (:layer, :colors) in layers)
    {
      ...layer,
      'id': layerId(source, layer),
      'source': source,
      'paint': {
        ...?layer['paint'] as Map<String, Object?>?,
        for (final MapEntry(key: property, value: rgb) in colors.entries)
          property: colorText(dimmed(rgb, brightness)),
      },
    },
];

/// The id of the one of [osmLayers] or [contourLayers] whose layer is [layer], drawing [source].
String layerId(String source, Map<String, Object?> layer) =>
    '$source/${layer['id']}';

/// The font every label of [vectorLayers] is drawn in, by the name of the
/// directory its glyphs are under; see installGlyphs.
const labelFont = 'NotoSansRegular';

/// The MapLibre style of the map with no sheet on it, the labels of those to
/// come from the glyphs under [glyphsDir]. It reads local files and nothing
/// else (ARCHITECTURE.md, decision 4).
String emptyStyle({required String glyphsDir}) => jsonEncode({
  'version': 8,
  'glyphs': 'file://$glyphsDir/{fontstack}/{range}.pbf',
  'sources': <String, Object?>{},
  'layers': [
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': '#000000'},
    },
    for (final zoom in sheetZooms)
      {
        'id': topOfSheets(zoom),
        'type': 'background',
        'layout': {'visibility': 'none'},
      },
  ],
});

/// The id of a layer that draws nothing: the sheets of the grid at [zoom] go
/// right below it, over any coarser sheets.
String topOfSheets(int zoom) => 'top-of-sheets-$zoom';

/// [rgb], 0xRRGGBB, with each channel scaled by [brightness].
int dimmed(int rgb, double brightness) {
  int channel(int shift) => ((rgb >> shift & 0xff) * brightness).round();
  return channel(16) << 16 | channel(8) << 8 | channel(0);
}

/// [rgb], 0xRRGGBB, as a CSS color.
String colorText(int rgb) => '#${rgb.toRadixString(16).padLeft(6, '0')}';

/// One of [vectorLayers] or [contourLayersOf]: the MapLibre layer without its source, and the
/// paint properties that are colors, each as 0xRRGGBB at full brightness.
typedef OsmLayer = ({Map<String, Object?> layer, Map<String, int> colors});

/// A feature's name as written there, or in English where that is not in
/// the Latin script, the one the glyphs are for.
const _name = [
  'case',
  ['has', 'script'],
  [
    'coalesce',
    ['get', 'name:en'],
    '',
  ],
  [
    'coalesce',
    ['get', 'name'],
    '',
  ],
];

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

/// The source of the contours of the sheet whose map is the source [map].
String contourSource(String map) => '$map/contours';

/// The layer of the map in the source [map] that its contours go right below:
/// over the land's colors, and under all else.
String aboveContours(String map) => '$map/water';

/// How far apart the contours are drawn, in meters, from each zoom on. The
/// pipeline's `contourSteps` are the same.
const contourSteps = {
  0: 1000,
  4: 500,
  6: 200,
  8: 100,
  10: 50,
  12: 20,
  13: 10,
  14: 5,
};

/// A filter for contours on every [nth] step of the zoom.
List<Object?> _everyContour(int nth) => [
  '==',
  [
    '%',
    ['get', 'ele'],
    [
      'step',
      ['zoom'],
      contourSteps.values.first * nth,
      for (final MapEntry(key: zoom, value: step) in contourSteps.entries.skip(
        1,
      )) ...[zoom, step * nth],
    ],
  ],
  0,
];

/// What [contourLayersOf] draws, bottom up: a line on each step, a heavier one
/// on every fifth, and those ones' heights.
final List<OsmLayer> contourLayers = [
  for (final (id, nth, width, rgb) in [
    ('contour', 1, 0.7, 0xb38659),
    ('index_contour', 5, 1.4, 0x915828),
  ])
    (
      layer: {
        'id': id,
        'type': 'line',
        'source-layer': 'contour',
        'filter': _everyContour(nth),
        'paint': {'line-width': width},
      },
      colors: {'line-color': rgb},
    ),
  (
    layer: {
      'id': 'contour_height',
      'type': 'symbol',
      'source-layer': 'contour',
      'filter': _everyContour(5),
      'layout': {
        'symbol-placement': 'line',
        'text-field': [
          'to-string',
          ['get', 'ele'],
        ],
        'text-font': [labelFont],
        'text-size': 11,
        // The digits' halos overlap, hiding the line between any two.
        'text-letter-spacing': -0.05,
      },
      // As wide as MapLibre draws one, a quarter of the size.
      'paint': {'text-halo-width': 2.75},
    },
    colors: {'text-color': 0x915828, 'text-halo-color': 0xf4f1e8},
  ),
];

/// What [vectorLayers] draws, bottom up: land and its cover, water, ways, then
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
    ('cover_farmland', ['farmland'], 0xefe9d4),
    ('cover_grass', ['grassland'], 0xe2ecc8),
    ('cover_scrub', ['scrub'], 0xd3dfb3),
    ('cover_forest', ['forest'], 0xbcd5a0),
    ('cover_barren', ['barren'], 0xdcd7ce),
    ('cover_built', ['urban_area'], 0xe2ddd6),
    ('cover_glacier', ['glacier'], 0xffffff),
  ])
    (
      layer: {
        'id': id,
        'type': 'fill',
        ..._ofKind('landcover', kinds),
        'paint': {'fill-antialias': false},
      },
      colors: {'fill-color': rgb},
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
      'id': 'border',
      'type': 'line',
      ..._ofKind('boundaries', ['country']),
      'paint': {'line-width': 1.5},
    },
    colors: {'line-color': 0x7b4fa0},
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
        'text-field': _name,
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
        'text-field': _name,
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
