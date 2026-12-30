/// Whose the app is, and the data and lettering it shows, and under which
/// licenses. Pure Dart.
library;

/// A work in the app: what the app takes from it, whose it is, and its
/// license, with where to read more.
typedef Credit = ({String use, String owner, String license, String url});

/// The app itself, then every work it may show, whichever archives the
/// phone holds.
const List<Credit> credits = [
  (
    use: 'CHARTTA',
    owner: '© 2026 Bryan Richter.',
    license: 'GNU Affero General Public License 3.0',
    url: 'github.com/chreekat/chartta',
  ),
  (
    use: 'MAP, OVERVIEW AND OUTSIDE FINLAND',
    owner: '© OpenStreetMap contributors. Tiles by Protomaps.',
    license: 'Open Database License (ODbL) 1.0',
    url: 'openstreetmap.org/copyright',
  ),
  (
    use: 'MAP, FINLAND',
    owner:
        'Contains data from the National Land Survey of Finland '
        '(Maanmittauslaitos), Topographic map series.',
    license: _ccBy,
    url: _ccByUrl,
  ),
  (
    use: 'ELEVATION TILES',
    owner: '© Mapterhorn, from the terrain models below among others.',
    license: 'Each source under its own license',
    url: 'mapterhorn.com/attribution',
  ),
  (
    use: 'ELEVATION, FINLAND',
    owner:
        'Contains data from the National Land Survey of Finland, '
        'Elevation model 2 m, 2025.',
    license: _ccBy,
    url: _ccByUrl,
  ),
  (
    use: 'ELEVATION, ENGLAND',
    owner:
        '© Environment Agency, LIDAR Composite Digital Terrain Model 1 m. '
        '$_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    use: 'ELEVATION, WALES',
    owner: 'Welsh Government and Natural Resources Wales, DTM 1 m. $_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    use: 'ELEVATION, SCOTLAND',
    owner: 'Scottish Government, LiDAR for Scotland Phase 1. $_ogl',
    license: _oglName,
    url: _oglUrl,
  ),
  (
    use: 'ELEVATION, PORTUGAL',
    owner:
        'Direção-Geral do Território, Digital Elevation Models of mainland '
        'Portugal.',
    license: _ccBy,
    url: _ccByUrl,
  ),
  (
    use: 'ELEVATION, ELSEWHERE',
    owner:
        'Copernicus GLO-30: © DLR e.V. 2010-2014 and © Airbus Defence and '
        'Space GmbH 2014-2018, provided under COPERNICUS by the European '
        'Union and ESA; all rights reserved.',
    license: 'Copernicus full, free and open license',
    url: 'dataspace.copernicus.eu',
  ),
  (
    use: 'MAP LETTERING',
    owner: 'Noto Sans, © 2022 The Noto Project Authors.',
    license: 'SIL Open Font License 1.1',
    url: 'scripts.sil.org/OFL',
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
