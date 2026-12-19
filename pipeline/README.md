# pipeline

Turns official map data into the archives the app reads (ARCHITECTURE.md,
decision 3). Today: `bin/crawl.dart` fetches MML's raster `maastokartta`
WMTS tiles of a bounding box over a zoom range into an MBTiles file and
converts it with `pmtiles convert`. The root README has the command; `--help`
the options. The dev shell (`flake.nix`) has Dart, `pmtiles` and sqlite.

`bin/elevation.dart` cuts the elevations of a bounding box out of
[Mapterhorn](https://mapterhorn.com)'s terrain tiles, with `pmtiles
extract`, into `<name>-elevation.pmtiles`. It needs no key.

The API key is read from the file `--key-file` names and sent as the user
name of HTTP basic auth; it is never written anywhere. A 429 or 5xx answer
stops the crawl; `--resume` continues an interrupted one.

Tests: `dart test`.
