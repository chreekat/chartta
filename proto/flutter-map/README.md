# chartta: `flutter_map` prototype

Candidate A from [ARCHITECTURE.md](../../ARCHITECTURE.md): pure-Dart raster
rendering with [`flutter_map`](https://pub.dev/packages/flutter_map) 8.3.2,
MML's `maastokartta` WMTS tiles, and a tile store of our own in SQLite. It
implements the slice "What decides it" asks for, as far as raster tiles allow:

1. The test area (Pallas-Yllästunturi plus Olos) with one-finger pan and
   pinch zoom; rotation, fling, double-tap and long-press gestures dead.
2. `DL AREA` downloads the area at zoom 8-15 into the store; the map layer
   reads only from the store and never touches the network.
3. `N-UP` / `HDG-UP` soft keys, boxed when active; `HDG-UP` rotates the map
   to a fixed 45° (there is no compass package in the tree; see Rough edges).
4. Feature picking: not possible with raster tiles. A tap does nothing; see
   "Feature picking" below.

Nothing here has run on a phone yet. Everything under "Measured" was done on
the laptop on 2026-11-24; the phone-side criteria (frames dropped while
panning, cold start) are still open.

## What's here

- `flake.nix` / `flake.lock` / `.envrc`: `proto/flutter`'s toolchain plus
  Android platform 35 and CMake 3.22.1, both demanded by `path_provider`'s
  `jni` plugin (see Rough edges).
- `lib/tiles/`: plain Dart, no Flutter imports.
  - `tile_range.dart`: bounding box and zoom range to tile coordinates.
  - `tile_store.dart`: the SQLite table `tile(z, x, y, bytes, fetched_at)`.
  - `downloader.dart`: fetch-and-store loop, at most 4 requests in flight,
    stops on the first non-200 answer or network error.
  - `mml.dart`: MML WMTS URL, basic-auth header, the `MissingApiKey` error.
  - `test_area.dart`: the bounding box and zoom range of the bake-off.
- `lib/map/store_tile_provider.dart`: the `TileProvider` that serves
  `TileLayer` from the store.
- `lib/ui/`: the soft key widget and the monochrome scheme.
- `lib/main.dart`: the page: status row, map, right-hand key column.
- `tool/download.dart`: the laptop downloader and measurement CLI.
- `test/`: unit tests for the tile math, the store, the downloader, the MML
  client, the tile provider, and widget tests for the keys and the map's
  gesture flags.

## Run it on the phone

Toolchain and phone pairing are exactly as in
[`proto/flutter/README.md`](../flutter/README.md) (direnv, `flutter doctor`,
`adb pair` / `adb connect`), with one addition: the MML API key. It lives in
`../../.maanmittauslaitos` (git-ignored, mode 600) and is compiled into the
app as a Dart define, never written anywhere in the tree:

```sh
cd proto/flutter-map
direnv allow
./run-hot.sh                      # flutter run + hot reload on save, with the key
```

`run-hot.sh` refuses to start if the key file is missing. For a sideloadable
APK pass the define yourself:

```sh
flutter build apk --dart-define=MML_API_KEY="$(cat ../../.maanmittauslaitos)"
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Without the define the app still builds and runs; pressing `DL AREA` then
shows `NO KEY` on the key and downloads nothing.

On the phone: the map starts over the test area at zoom 10 on a grey
background, because the store is empty. Press `DL AREA`; the key shows
`DL nn%` and is boxed while the run lasts (pressing it again cancels), then
`DL DONE`, or `DL 429` / `DL 5xx` / `DL FAIL` if MML refused or the
connection died. Downloaded tiles appear as soon as the run ends. Then turn
the radio off and pan: the map must behave exactly as before. The status row
shows the zoom, the orientation (`N-UP` or `HDG 045`), the store's size and
the MML attribution.

The store is `tiles.sqlite` under the app's support directory
(`/data/data/net.chreekat.chartta_tb_flutter_map/files/`); uninstalling the
app removes it.

## Download on the laptop

The same downloader, as a CLI:

```sh
dart run tool/download.dart --dry-run                   # tile counts only, no key needed
dart run tool/download.dart --key-file ../../.maanmittauslaitos --db tiles.sqlite
dart run tool/download.dart --help                      # bbox, zoom range, concurrency
```

It prints one row per zoom level (tiles, fetched, skipped, payload, wall
time, MML latency median / p95 / max) and the file size at the end. Tiles
already in the store are skipped, so a stopped run resumes by rerunning the
same command. `tiles.sqlite` in this directory is git-ignored.

## Measured

Laptop, 2026-11-24, from this directory. Network: the author's home
connection; MML latency is as seen from here.

### Download of the test area, zoom 8-15

`dart run tool/download.dart --key-file ../../.maanmittauslaitos --db tiles.sqlite`,
4 requests in flight. The run was interrupted once at zoom 14 by a dropped
connection (MML closed a connection before the response header; not a 429
or 5xx) and resumed with the same command; the wall times below are the sum
of both runs and the latencies are the first run's for zoom 8-13 and the
second run's for zoom 14-15.

| zoom | tiles | PNG payload | avg / tile | wall | MML latency median / p95 / max |
|---:|---:|---:|---:|---:|---|
| 8 | 6 | 0.06 MB | 10.2 KiB | 0.5 s | 404 / 429 / 429 ms (first requests, cold connection) |
| 9 | 15 | 0.22 MB | 14.0 KiB | 0.3 s | 63 / 72 / 75 ms |
| 10 | 40 | 0.74 MB | 18.0 KiB | 0.7 s | 68 / 81 / 86 ms |
| 11 | 120 | 2.69 MB | 21.9 KiB | 2.1 s | 63 / 78 / 88 ms |
| 12 | 420 | 9.05 MB | 21.0 KiB | 7.3 s | 62 / 82 / 105 ms |
| 13 | 1 534 | 20.94 MB | 13.3 KiB | 29.1 s | 66 / 98 / 654 ms |
| 14 | 5 967 | 79.50 MB | 13.0 KiB | 121.0 s | 65 / 123 / 1 461 ms (first run, 5 335 tiles); 68 / 112 / 495 ms (resume, 632 tiles) |
| 15 | 23 432 | 193.67 MB | 8.1 KiB | 729.6 s | 71 / 241 / 4 810 ms |
| **8-15** | **31 534** | **306.86 MB** | 9.5 KiB | **14.8 min** | |

Throughput at zoom 15: 32 tiles/s, 265 kB/s, bounded by the 4-request
politeness cap and MML's ~70 ms per tile, not by bandwidth. MML returned no
429 and no 5xx in 31 534 requests.

Bytes on disk: **360.64 MB** as downloaded (payload plus 17.5% SQLite
overhead). That store used a `WITHOUT ROWID` table; copying the same rows
into a plain rowid table gives **331.36 MB** (8.0% overhead), and `VACUUM`
of the original recovers almost nothing (358.87 MB). The code now creates
the rowid layout; the 331 MB figure is what a fresh download would produce
(inferred from the copy, not re-downloaded).

Zoom 16 would add **93 063 tiles** (computed). Extrapolated from the
measured zoom-15 average of 8 265 B per tile: **769 MB** of payload, about
830 MB on disk at 8% overhead; at the overall 8-15 average (9.7 KiB per
tile) it would be 906 MB payload. Either way zoom 16 triples the download,
and 8-16 lands around 1.1-1.2 GB for one national park.

Tile sizes range from 103 B (blank tiles: lakes, featureless fell) to
40 KB (dense contour and label areas).

### APK and build times

Gradle, AGP, Kotlin and Maven dependencies were already in `~/.gradle` from
`proto/flutter`. Another agent was building the MapLibre candidate on the
same machine during all of these, so the times are upper bounds: load
average was 25 during the first two, 8 and falling during the clean pair.

| | |
|---|---|
| Debug APK (all ABIs, debug engine) | 160.3 MB |
| Release APK (fat, debug-signed) | 49.7 MB |
| `flutter build apk --debug`, first successful build of this project (includes the `jni` plugin's CMake/NDK build) | 6 min 2 s |
| `flutter build apk --debug` after a one-line edit to `lib/main.dart`, loaded machine | 3 min 38 s, 2 min 24 s |
| same, machine quieter (load 8) | 1 min 31 s, 1 min 21 s |
| `flutter build apk` (release), first time | 4 min 28 s |
| `flutter test` (37 tests, including SQLite and image decoding) | 8-15 s |

`proto/flutter` rebuilt a one-line edit in 27 s on an idle machine; the
80-90 s here is not isolated enough to blame on the project (`jni`'s native
build, `sqlite3`'s hook) rather than on the load. Unverified.

## Gesture and soft-key verdict

Could DESIGN.md's rules be enforced exactly? Almost, with one deviation.

- **Rotation gesture: dead.** `InteractionOptions.flags` is
  `drag | pinchZoom | pinchMove`; `rotate`, `flingAnimation`,
  `doubleTapZoom`, `doubleTapDragZoom` and `scrollWheelZoom` are off, and
  `cursorKeyboardRotationOptions` is disabled. A widget test pins the flag
  set. `MapOptions.onTap`, `onLongPress` and `onSecondaryTap` are unset, so
  those gestures do nothing. All of this is pure Dart in `flutter_map`;
  nothing had to be fought at the platform level.
- **Rotation via the control: works.** `HDG-UP` calls
  `MapController.rotate(45)`, `N-UP` rotates back to 0, the camera reports
  the rotation, the key boxes follow. Pinch and drag keep working on the
  rotated map (verified in the widget test for the controller; the gestures
  themselves only on the phone).
- **The deviation: two-finger pan.** `flutter_map` anchors a pinch zoom to
  the pinch's focal point only when `pinchMove` is also enabled; with
  `pinchZoom` alone it zooms about the screen centre (read in
  `map_interactive_viewer.dart`, `_handleScalePinchZoomAndMove`). So the
  choice is between "pinch zooms about its centre, and two fingers can also
  pan" and "pinch zooms about the screen centre". This build takes the
  first. DESIGN.md's table lists neither two-finger pan nor centre-anchored
  zoom; two-finger pan is the smaller lie, since the effect (pan) is one the
  table already has. Exact enforcement would mean a custom gesture layer
  (`flutter_map`'s is about 1 000 lines of Dart and forkable) or an upstream
  option; not done here.
- **Soft keys: exact.** Uppercase monospace labels, 56 dp tall, the column
  reaches the screen edge, boxed when active, filled while pressed, no
  animation anywhere (`TileDisplay.instantaneous`, no transitions). Labels
  are fixed-width across states: `DL AREA`, `DL 42%`, `DL DONE`, `DL 429`.
- **Labels rotate with the map** in `HDG-UP`, as raster tiles must. On the
  laptop this is a known property, not an observation.

## Feature picking

Not possible: a raster tile is pixels. Tapping a hut can at best report the
coordinate under the finger; knowing it is a hut needs separate vector data
(MML's topographic database as MVT, or a hand-made POI set) drawn or
indexed on top. The map does nothing on tap, rather than pretend. If
`flutter_map` wins, picking is an additional data pipeline, not a map
engine feature.

## Tile store: own table, not `flutter_map_tile_caching`

Written here rather than taken from `flutter_map_tile_caching` (FMTC).
License was not the reason (GPL-3 is fine under AGPL). FMTC is a cache
first: it stores through its own ObjectBox backend, keeps a network
provider in the loop with the store as a fallback, and its region download
is tied to that provider. ARCHITECTURE.md decision 4 wants the opposite
order (store is the only source, downloading is a separate activity) and
decision 7 wants SQLite. The store here is a 100-line class plus a
60-line provider, tested, and the same table the real app can keep. FMTC would be
worth a second look only for its region shapes (polygon, line buffer)
if rectangular areas prove too coarse.

## Rough edges

- **Not run on a phone.** Verified locally: `flutter analyze` clean,
  `flutter test` (37 tests) green, `flutter build apk --debug` and
  `flutter build apk` succeed. Pan, pinch, rotation on screen, the download
  from the app, and offline rendering are inferred from the tests and the
  laptop run, not seen.
- **`path_provider` dragged in native code.** `path_provider_android` 2.3
  is built on the `jni` plugin, which compiles against Android SDK 35 and
  builds C++ with CMake 3.22.1. Two failed Gradle runs and two more lines
  in `composeAndroidPackages` (the NixOS wall from the root README). It is
  the only native code in the tree and it is there to learn one directory
  path. Dropping the package for a hard-coded `/data/data/<id>/files` or a
  one-method platform channel would remove it.
- **`sqlite3` 3.x ships SQLite as a Dart build hook**: a prebuilt
  `libsqlite3` is downloaded from the package's GitHub release at build
  time, checked against a sha256 in the package. One more fixed-output
  fetch outside Nix, alongside Gradle's. `sqlite3_flutter_libs` is
  end-of-life and not used.
- **Download runs on the UI isolate.** HTTP is async, but each SQLite
  insert is a synchronous call on the main thread. Fine for 31 534 small
  inserts; a background isolate is the right home before AREAS ships.
- **Missing tiles are blank.** A tile not in the store decodes to a 1x1
  transparent PNG, so the layer's grey background shows through. The
  alternative, letting the load fail, makes `flutter_map` `debugPrint` one
  line per missing tile. There is no "no data" hatching yet.
- **No compass.** `HDG-UP` is a fixed 45°. A compass is a plugin
  (`flutter_compass` or similar), so adding it would also add native code;
  it was not needed to prove the control path.
- **One area, hard-coded.** `DL AREA` always downloads the test area at
  zoom 8-15. AREAS mode, size preview before download, per-area bookkeeping
  and map edition dates are the real app's job.
- **Overzoom to 17.** `TileLayer.maxNativeZoom` is 15 and `MapOptions.maxZoom`
  17, so zoom-15 tiles are scaled up beyond 15 rather than showing blank.
  Whether scaled raster at zoom 16-17 is legible enough for a trekker is a
  phone question.
- **No status-row coordinates or scale bar** yet; it shows zoom, orientation,
  store size and attribution, which is what this bullet needed.
