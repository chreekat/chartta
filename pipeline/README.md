# pipeline

Turns official map data into the archives the app reads (ARCHITECTURE.md,
decision 3). Today: `bin/crawl.dart` fetches MML's raster `maastokartta`
WMTS tiles of a bounding box over a zoom range into an MBTiles file and
converts it with `pmtiles convert`. The root README has the command; `--help`
the options. The dev shell (`flake.nix`) has Dart, `pmtiles` and sqlite.

`bin/elevation.dart` cuts the elevations of a bounding box out of
[Mapterhorn](https://mapterhorn.com)'s terrain tiles, with `pmtiles
extract`, into `<name>-elevation.pmtiles`. It needs no key.

`bin/osm.dart` cuts a bounding box out of the newest of
[Protomaps](https://protomaps.com)' daily builds of its OpenStreetMap
vector tiles, zooms 0 to 15, into `<name>-osm.pmtiles`. It needs no key.

Each covers every fine sheet its bounding box touches, whole; only the
crawl covers the coarse sheets too. `bin/sheets.dart` cuts the archives
into the sheets that `chart/` publishes.

`bin/contours.dart` traces the contours of each sheet of a grid from an
elevation archive, into the sheet's directory beside its map. `--grid 0`, for
both it and `bin/elevation.dart`, is the overview, and `--grid 6` the coarse
sheets, which want their elevations whole: the fine sheets' archive has only
the ground of those. It runs `gdal_contour` and `tippecanoe`.

`bin/credits.dart` writes whose the data is into each sheet's directory, from
the sources in `lib/credits.dart`. Run it last: `chart/` publishes no archive
without its credits.

`bin/overview.dart` cuts the world's zooms 0 to 5 out of the same build of
Protomaps', into the overview, the sheet `0/0/0`. It needs no key.

The API key is read from the file `--key-file` names and sent as the user
name of HTTP basic auth; it is never written anywhere. A 429 or 5xx answer
stops the crawl; `--resume` continues an interrupted one.

Tests: `dart test`.
