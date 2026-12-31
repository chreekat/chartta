/// Whose the data of the archives is, and under which licenses, as the
/// service passes it on to the app.
library;

import 'package:pmtiles/pmtiles.dart';

/// Whose some data is, and its license, with where to read more.
typedef Attribution = ({String owner, String license, String url});

/// The attributions of a sheet's archives, by their names in its manifest,
/// where its map's tiles are of [map]. Null for tiles of no source known.
Map<String, List<Attribution>>? creditsFor(TileType map) {
  final ofMap = switch (map) {
    TileType.mvt => _protomaps,
    TileType.png || TileType.jpeg || TileType.webp => _landSurvey,
    _ => null,
  };
  if (ofMap == null) return null;
  // Contours are traced from the elevations.
  return {'map': ofMap, 'contours': _mapterhorn, 'elevation': _mapterhorn};
}

/// What Protomaps' tiles are made of.
const List<Attribution> _protomaps = [
  (
    owner: '© OpenStreetMap contributors. Tiles by Protomaps.',
    license: 'Open Database License (ODbL) 1.0',
    url: 'openstreetmap.org/copyright',
  ),
  (
    owner:
        'Land cover: © ESA WorldCover project 2020 / Contains modified '
        'Copernicus Sentinel data (2020) processed by ESA WorldCover '
        'consortium.',
    license: _ccBy,
    url: _ccByUrl,
  ),
];

/// The crawled raster map.
const List<Attribution> _landSurvey = [
  (
    owner:
        'Contains data from the National Land Survey of Finland '
        '(Maanmittauslaitos), Topographic map series.',
    license: _ccBy,
    url: _ccByUrl,
  ),
];

/// Mapterhorn's terrain tiles, wherever they are of.
const List<Attribution> _mapterhorn = [
  (
    owner: '© Mapterhorn, from the terrain models below among others.',
    license: 'Each source under its own license',
    url: 'mapterhorn.com/attribution',
  ),
  (
    owner:
        'Contains data from the National Land Survey of Finland, '
        'Elevation model 2 m, 2025.',
    license: _ccBy,
    url: _ccByUrl,
  ),
  (
    owner:
        '© Environment Agency, LIDAR Composite Digital Terrain Model 1 m '
        '(England). $_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    owner: 'Welsh Government and Natural Resources Wales, DTM 1 m. $_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    owner: 'Scottish Government, LiDAR for Scotland Phase 1. $_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    owner:
        'Direção-Geral do Território, Digital Elevation Models of mainland '
        'Portugal.',
    license: _ccBy,
    url: _ccByUrl,
  ),
  (
    owner:
        'Copernicus GLO-30: © DLR e.V. 2010-2014 and © Airbus Defence and '
        'Space GmbH 2014-2018, provided under COPERNICUS by the European '
        'Union and ESA; all rights reserved.',
    license: 'Copernicus full, free and open license',
    url: 'dataspace.copernicus.eu',
  ),
];

const _ccBy = 'Creative Commons Attribution 4.0 International (CC BY 4.0)';
const _ccByUrl = 'creativecommons.org/licenses/by/4.0';

const _oglName = 'Open Government Licence v3.0';
const _oglUrl = 'nationalarchives.gov.uk/doc/open-government-licence/version/3';

/// The statement the Open Government Licence asks for.
const _ogl =
    'Contains public sector information licensed under the Open Government '
    'Licence v3.0.';
