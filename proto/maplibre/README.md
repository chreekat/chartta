# chartta: prototype B, MapLibre Native

One of the two side-by-side prototypes that decide chartta's map engine
(ARCHITECTURE.md, "The open decision"). This one renders MML's
topographic-database vector tiles with MapLibre Native through the `maplibre`
Flutter plugin, offline from an MBTiles file that a Dart CLI in `tool/`
crawls on the laptop. The other candidate is `../flutter-map`.

Measured on this machine on 2026-11-24, with no phone attached. Nothing has
run on a device; every claim about the running app is marked as such.

## Plugin choice: `maplibre` 0.4.0, not `maplibre_gl` 0.28.0

Both are published by the verified `maplibre.org` publisher under
BSD-3-Clause. Checked on pub.dev and in the packages' sources on 2026-11-24:

| Requirement | `maplibre` 0.4.0 (published ~2026-11-19) | `maplibre_gl` 0.28.0 (published ~2026-11-03) |
|---|---|---|
| (a) rotation off, pinch zoom on | `MapOptions.movements: MapMovements(rotate: false, pitch: false)`; gestures are recognized in Dart (`MapGestureDetector` in `maplibre_platform_interface`), so the twist of a pinch is simply not applied while its scale still zooms | `MapLibreMap(rotateGesturesEnabled: false, tiltGesturesEnabled: false)`, flags forwarded to the native SDK's gesture handling |
| (b) programmatic bearing | `MapController.moveCamera(CameraUpdate.position(bearing: 45))` | `CameraUpdate` class exists; its bearing method was not confirmed on the pages fetched |
| (c) offline | `mbtiles:///abs/path` and `pmtiles://file:///abs/path` as source URLs (docs/sources/tiles.md), plus `OfflineManager` regions | offline regions (`downloadOfflineRegion`, `installOfflineMapTiles`) and PMTiles sources; no MBTiles mentioned |
| (d) feature picking | `MapController.queryRenderedFeatures(QueryGeometry.point(screenPoint))` returns `RenderedFeature`s with `sourceLayer`, `layerId`, `properties` | "feature state" listed; `queryRenderedFeatures` not seen on the pages fetched (it exists in older versions I know of, unverified for 0.28) |

`maplibre` won on (a): the gestures live in Dart, which is exactly what
ARCHITECTURE.md asks for ("the UI layer owns every gesture"), and on (c): a
documented MBTiles source matches the planned architecture with no
conversion step. The costs: 0.4.0 is five days old and rewrote much of the
API ("MapOptions.movements and MapOptions.gestures replace the gesture
flags", changelog), and its Android side is a C API (`maplibre_native_ffi`)
whose prebuilt library the build downloads from GitHub, see Rough edges.
MapLibre Native itself ships `mbtiles_file_source.cpp` unconditionally in
`platform/default/sources.cmake` (checked in the maplibre-native repository);
whether the prebuilt library the plugin downloads includes it was not
verified on a device.

## What's here

- `flake.nix` / `flake.lock` / `.envrc`: `../flutter`'s devShell plus what
  this plugin needs: Android platform 35 (the `jni` package, a dependency
  of `maplibre_native`, compiles against API 35), CMake 3.22.1 (`jni` builds
  its `dartjni` library with `externalNativeBuild`), and `sqlite` for the
  CLI. Without the first two Gradle fails with "Failed to find target with
  hash string 'android-35'" and then with a missing CMake; both observed.
- `lib/main.dart`: the app. `lib/offline_style.dart` rewrites MML's style
  for local data, `lib/feature_label.dart` names a picked feature,
  `lib/soft_key.dart` is the TSD soft key. Tests in `test/`.
- `assets/mml/backgroundmap.json`: MML's `backgroundmap` style (CC BY 4.0,
  © Maanmittauslaitos) with the API key stripped from its two URLs. The
  app supplies the key as a basic-auth header instead, so no file ever
  holds it.
- `tool/`: a standalone Dart package. `dart run bin/crawl.dart` crawls the
  tiles of a bbox and zoom range into an MBTiles file and the style's glyphs
  into a directory. Tests in `tool/test/`.
- `run-hot.sh`: `../flutter/run-hot.sh` plus
  `--dart-define=MML_API_KEY=$(cat ../../.maanmittauslaitos)`.
- `patches/`: changes to pub packages. `flake.nix` fetches each package's
  archive from pub.dev, applies its patches, and the dev shell copies the
  result to `vendor/` (git-ignored; a copy, because Gradle needs a plugin's
  directory writable). `pubspec_overrides.yaml` points pub at the copy. One
  patch today: `maplibre_native` creates its map only once Flutter has the
  view's metrics, see the comment in the patch.
- `android/`: the stock `flutter create --platforms=android` project plus
  `../flutter`'s `gradle.properties` line that turns SDK auto-download off.
  No Kotlin, Gradle or manifest edits beyond that.

## Running it

```sh
cd proto/maplibre
direnv allow                 # or: nix develop path:.
flutter test && (cd tool && dart test)
```

Phone setup and the adb loop are in [../flutter/README.md](../flutter/README.md).

**Online mode** (needs the key file at `../../.maanmittauslaitos`):

```sh
./run-hot.sh                 # flutter run with the key as a dart-define
```

**Offline mode** (needs no key at all):

```sh
cd tool
dart run bin/crawl.dart --out ../area --key-file ../../../.maanmittauslaitos
# writes area/pallas.mbtiles and area/glyphs/<font>/<range>.pbf
adb push ../area /sdcard/Android/data/net.chreekat.chartta_tb_maplibre/files/area
```

Then install the app (`flutter build apk --debug` and `adb install -r`, or
`flutter run`), turn the phone's radios off, press `LOAD AREA`. The key is
boxed while the area is loaded; the status row's second line names the
file, or says `NO AREA IN <path>` when nothing is there. `LOAD AREA` again
returns to the online style. The app looks in its external files directory
(`getExternalStorageDirectory()`, which on Android is the path above)
because `adb push` can write there without root. I expect that to hold on
Android 11+ too, where only other apps are locked out of `Android/data`,
but have not tried it; if the push is refused, change the path in
`_findArea` (`lib/main.dart`) to one you can write and the app can read.

`tool/` options: `--zoom 8-15` (default; clamped to the source's maxzoom,
14), `--bbox west,south,east,north`, `--concurrency 4`, `--glyph-ranges`,
`--resume` to add to an existing file, `--name`.

## Measurements

### The crawl (laptop, 4 concurrent requests, this network, 2026-11-24)

| zoom | tiles | missing | raw bytes from MML | gzip, as stored | wall | response ms, median / p95 / max |
|---|---|---|---|---|---|---|
| 8 | 6 | 0 | 32 KB | 21 KB | 1.1 s | 803 / 947 / 947 |
| 9 | 15 | 0 | 257 KB | 165 KB | 1.4 s | 75 / 403 / 1230 |
| 10 | 40 | 0 | 342 KB | 239 KB | 0.9 s | 67 / 87 / 135 |
| 11 | 120 | 0 | 1,709 KB | 1,120 KB | 4.8 s | 79 / 501 / 655 |
| 12 | 420 | 0 | 4,690 KB | 3,190 KB | 10.5 s | 69 / 300 / 790 |
| 13 | 1,534 | 0 | 5,967 KB | 4,461 KB | 28.4 s | 63 / 95 / 544 |
| 14 | 5,967 | 0 | 106,036 KB | 57,424 KB | 201.5 s | 76 / 255 / 1191 |
| **8–14** | **8,102** | **0** | **119 MB** | **66.6 MB** | **249 s** | |

`area/pallas.mbtiles`: **74,850,304 bytes** (71.4 MiB) on disk for 8,102
tiles; SQLite's page slack and the unique index add 16 MB over the blobs,
and `VACUUM` recovers none of it (tried: 74,842,112 bytes). Tile sizes at
z14 run from 180 B (empty fells) to 35 KB; z14 is 89% of the bytes.
Whole run including glyphs: 6 min 24 s wall, of which the crawl itself
249 s and the rest `dart run` compiling and running the sqlite3 build hook.

- Tiles are stored gzip-compressed, as the MBTiles spec requires for `pbf`;
  "raw" is the bytes MML sent. MapLibre's MBTiles reader decompresses on
  read.
- MML's TileJSON says `maxzoom: 14`, so the crawl stops there. The server
  does answer at z15, z16 and z17 (HTTP 200): single probes near
  Pallastunturi returned 3.5 KB, 1.4 KB and 0.9 KB tiles holding only
  contours (`korkeus`), area borders and a few `symboli` points, a fraction
  of the z14 tile's layers. Whether that is real higher-zoom data or a
  server-side cut of the z14 data was not determined. Counting them for the
  bbox: z15 would add 23,432 tiles, z16 93,063 tiles. At the probed sizes
  (3.5 KB and 8.7 KB raw) z15 would be somewhere between 80 and 200 MB raw;
  not measured.
- Response times over one keep-alive `http.Client`: median 63–79 ms per
  zoom, p95 under 0.5 s, worst 1.2 s (z8's 803 ms median is the connection
  setup over six requests). Single `curl` probes without connection reuse
  were bimodal: 250–450 ms or ~2.6 s, for tiles and glyphs alike.
- No 429 or 5xx was seen. The crawl stops and reports on the first one.
- Glyphs: 16 files, 1,560,360 bytes (1.49 MiB), fetched in 0.5 s, 0
  missing. The style uses four font stacks
  (`Liberation Sans NLSFI`, `… Bold`, `… Left`, `… Right`); ranges 0–1023
  cover Finnish, Swedish and Sámi names. There is no sprite in either MML
  style.

### Builds and sizes

| | measured |
|---|---|
| devShell additions beyond `../flutter` | Android platform 35, CMake 3.22.1, `sqlite`; Android SDK closure 4.86 GB (`nix path-info -S`), up from 4.4 GiB |
| `flutter build apk --debug`, first time with the plugin (warm `~/.gradle` from `../flutter`, cold plugin downloads) | 7 min 52 s wall (Gradle 456 s), on the stock `flutter create` app with the plugin added; it downloaded the three Android `libmaplibre-native-c` archives. The first build of this app after its pubspec changed: 5 min 52 s (Gradle 247 s) |
| `flutter build apk --debug` after a one-line edit to `lib/main.dart` | 3 min 55 s wall, of which Gradle 114 s; the rest is `nix develop` entry (~25 s), the Dart build hooks and the Flutter tool. `../flutter` without the plugin: 27 s |
| debug APK | 208,977,803 bytes (199 MiB) after the edit above; 188,845,785 bytes for the build before it, cause of the difference not chased. Three ABIs (arm64-v8a 66 MB, x86_64 53 MB, armeabi-v7a 41 MB uncompressed) plus 74 MB of debug assets; `libmaplibre-native-c.so` is 12.0 / 12.4 / 8.2 MB of that. `../flutter` without the plugin: 168 MB |
| `flutter build apk` (release), first time | 10 min 46 s wall, Gradle 518 s |
| release APK | 78,657,291 bytes (75 MiB), fat: arm64-v8a 27.6 MB, x86_64 29.4 MB, armeabi-v7a 21.1 MB, each holding the 8–12 MB `libmaplibre-native-c.so`. `../flutter` without the plugin: 45 MB. `--split-per-abi` not measured |
| native/Kotlin/Gradle added to the tree | none; one `gradle.properties` line copied from `../flutter` |

Not measured (no phone): frames dropped while panning, cold start, whether
the `mbtiles://` source and `file://` glyphs resolve on the device.

## Verdict on gestures and soft keys

Could DESIGN.md's rules be enforced exactly? In the code, yes, and more
directly than expected: `maplibre` 0.4.0 recognizes gestures in Dart
(`MapGestureDetector`), so the plugin's switches are the whole story, with
no native gesture handler behind them to fight.

- `MapMovements(rotate: false, pitch: false)`: a pinch zooms and pans, its
  twist changes nothing; nothing tilts.
- `MapGestures(doubleTap: false, doubleTapDrag: false, twoFingerDrag: false,
  secondaryDrag: false, scrollWheel: false)`: double tap, double-tap-drag
  and two-finger tilt do nothing. Long press is only recognized when
  `onLongClick` is set, which it isn't.
- Left on: `drag`, `pinch`, `fling` (pan inertia after a fast drag). Fling
  is not in DESIGN.md's table; it is one switch to turn off if the owner
  reads "no animation" as covering map inertia.
- `N-UP` and `HDG-UP` are two soft keys, the active one boxed; `HDG-UP`
  calls `moveCamera(CameraUpdate.position(bearing: 45))`, a fixed 45°
  because there is no heading source yet. `moveCamera`, not
  `animateCamera`, so the turn is instant as DESIGN.md asks.
- What fought: nothing in the gesture API. The soft-key column reaches the
  screen edge and keys are 56 dp tall. The status row grew a second line
  for messages (file loaded, errors), which DESIGN.md does not have.

Verified by reading `maplibre_platform_interface` 0.4.0's gesture detector
and by `flutter analyze`; not by touching a phone.

**Labels under rotation**: MapLibre draws point labels with
`text-rotation-alignment: viewport` by default, so place names stay upright
at any bearing; labels placed along lines (MML's `tienimet` layer, road
names) follow their line and rotate with it. Standard MapLibre behaviour,
not observed here.

## Verdict on offline

The shape matches ARCHITECTURE.md: the CLI produces an MBTiles file, the
app's style points its one vector source at `mbtiles://<path>` and its
glyphs at `file://<dir>/{fontstack}/{range}.pbf`, and the offline style
contains no `http` URL at all, so rendering cannot issue a network request
(pinned by `test/offline_style_test.dart`). MapLibre Native generates the
TileJSON from the file's `metadata` table and flips rows TMS-wise itself
(`mbtiles_file_source.cpp`, read in the maplibre-native repository), which
is the convention `tool/` writes (`tool/test/mbtiles_test.dart`). Glyph
paths: MapLibre percent-encodes the `{fontstack}` and `LocalFileSource`
percent-decodes the path, so the directory names with spaces should
resolve; inferred from the source, unverified.

Fallbacks, none used: PMTiles via `pmtiles://file://…` is also documented
by the plugin; the plugin's `OfflineManager` would download a region from
the live MML style but then needs the key on the phone.

## Rough edges

- **The `maplibre_native` patch is ours alone.** Not reported upstream yet
  (not in the plugin's issue tracker as of 2026-11-25). Behind it is a rule
  of the C library: a map's scale factor is fixed when the map is created,
  and a session resize carries only a logical size. So a device pixel ratio
  that changes while a map lives, as on a desktop window moved between
  displays, is not followed either, by the patch or by the plugin.
- **Feature picking, the MBTiles source and the glyph paths** are argued
  from documentation and source, not yet observed on a device; rendering
  and gestures are.
- **Build-time downloads outside Nix.** `maplibre_native_ffi` ships a Dart
  build hook that downloads the prebuilt `libmaplibre-native-c.so` per ABI
  from GitHub releases (sha256-pinned in the package, ~tens of MB per ABI)
  into `.dart_tool`. A Nix sandbox cannot build this app; neither can an
  offline laptop. The `jni` package compiles C with the NDK and CMake at
  build time.
- **The key is in any APK built by `run-hot.sh`.** `--dart-define` values
  are compiled into the Dart snapshot; a debug build made for online mode
  carries the key in its `libapp.so`/kernel blob, and `ps` shows it in the
  `flutter run` command line. Never ship such a build. `flutter build apk`
  without the define has no key; the offline mode needs none.
- **0.x API.** 0.4.0 changed the gesture, query and offline APIs five days
  before this was written; expect more of that.
- **Beyond zoom 14 the map overzooms.** The source's maxzoom is 14; the
  style's contours start at 11. Whether MML's z15+ tiles are worth
  crawling is open (see the crawl notes).
- **`flutter analyze` is slow here** (40–76 s) because the plugin's platform
  interface is large; `dart analyze` in `tool/` is instant.
- **Attribution** is the status row's `© Maanmittauslaitos`; the full
  license text behind an about key does not exist yet.
