# Chartta: architecture

A living document. It records the decisions that ripple widely. When code
and this document disagree, fix whichever is wrong. [VISION.md](VISION.md)
has the goals; [DESIGN.md](DESIGN.md) the UI language.

Claims are tagged **(verified)** when checked against documentation, a
build or the phone, and **(inferred)** when they follow from how the
pieces are known to work.

## Problem

A trekking map app lives or dies on three things: the map data it shows,
whether it keeps working with no network, and whether its controls can be
operated without thought. The architecture has to make offline the normal
path, keep Finland's official map data cheap to serve, and give the UI full
control over gestures so the design language in DESIGN.md is actually
enforceable.

## Goals

- The map is readable with the radio off.
- Finnish topographic map from the National Land Survey (Maanmittauslaitos,
  MML), in the look Finnish trekkers know.
- The UI layer owns every gesture, so an unwanted gesture can be made to do
  nothing.
- Per-user running cost near zero.

## Decisions committed to

1. **Flutter, Dart, Android first.** Picked after three throwaway
   prototypes (the root README keeps the comparison). One language for
   the UI and the logic behind it, hot reload, widget tests, and a
   self-contained Nix toolchain.

2. **Web Mercator (EPSG:3857) inside the app.** MML serves both its raster
   and vector tiles in the `WGS84_Pseudo-Mercator` tile matrix set as well
   as in ETRS-TM35FIN **(verified)**. Every mapping library speaks
   Mercator natively.

3. **MML data, repackaged by us; the app never talks to MML.** MML's open
   interface serves the raster topographic map (`maastokartta`) over WMTS
   and topographic-database vector tiles (MVT 2.1) with MML's own Mapbox
   GL styles, behind a personal API key **(verified: endpoints, key,
   formats)**. The data is under CC BY 4.0, and the interface's terms do
   not restrict redistribution **(verified 2026-11-25, MML's terms of use
   and license pages)**. A personal key cannot ship inside an app, so no
   build of the app carries the key or names an MML address; `pipeline/`
   alone talks to MML.

   The map products, in order. First the raster `maastokartta` as MML
   renders it: the official symbology with no style work. Then vector
   tiles built by our pipeline from the Maastotietokanta, MML's open
   topographic database, with a style that reads like the `maastokartta`.
   MML's own vector tileset is not that product: MML documents it as
   carrying less content than even the raster background map **(verified
   2026-11-24, MML's vector tile page)**, and the engine prototypes
   showed the gap on the phone. The pipeline is therefore a component in
   its own right, and where new regions plug in later (VISION.md). Today
   it crawls the `maastokartta` WMTS for a bounding box into a PMTiles
   archive that is pushed to the phone by hand **(verified on the phone,
   2026-11-25: MapLibre reads a `pmtiles://file://` raster archive)**.

4. **Offline is the only path.** The map layer reads tiles from a local
   archive, full stop. Rendering never blocks on the network, and never
   issues a request on its own.

5. **Modes are a sum type.** The TSD page model is a state machine.
   `Mode` is a Dart sealed class, and so is its `SubPage`; each variant
   carries the state that mode needs and nothing else. Everything the
   mode decides is a pure function of it: the soft-key layout
   (`softKeys`, `Mode -> SoftKeyLayout`), the status window (`status`),
   what a tap on the map does (`mapTap`), and the route window
   (`routeWindow`). A key's action is a pure transition, `step`, from the
   mode and the route to the next mode and an `Effect?`, a description
   of what the map must do. An edit that changes data as well as the mode
   (dropping, naming or deleting a waypoint, editing the route) is a pure
   function from the mode and that data to both, next to `step`. This is
   where muscle memory is enforceable: the functions are testable and
   their output is the layout.

6. **Plain Dart for state and dependencies.** State lives in the widget
   that owns it: `MapPage` holds the mode, the waypoints, the route (as
   waypoint indexes), where navigation stands along it, the map's
   brightness, the tracked position, and the advisories cleared; it
   applies the pure functions of decision 5 and of `tracking/` to them.
   The position source is `location/`: a stream of location events,
   which tracks again by itself when location returns, and a one-off fix,
   both used only from `MapPage`; code that needs a fix, like `perform`,
   is handed one as an argument. A hot reload remakes `MapPage`'s
   listeners, so their code changes take effect without a restart.
   No dependency-injection or state-management framework until plain
   Dart hurts.

   The domain code, `geo/`, `points/`, `routes/`, `modes/`, `tracking/`
   and `advisories/`, imports neither Flutter nor MapLibre, so it can
   grow (navigation, routing, elevation) without the engine. Places are
   `Place`, our own type, which names no coordinate format; `map/`
   converts to MapLibre's at the edge, and `location/` builds them from
   the GPS fix. At the edge, `map/` draws with `ui/`'s symbols; `ui/`
   does not reach into `map/`.

7. **MapLibre Native via the `maplibre` Flutter package.** The map
   products end in vector tiles of our own, and MapLibre is the one
   candidate that draws them; it draws the raster `maastokartta` today,
   so starting raster costs nothing. Decided from two throwaway
   prototypes, a pure-Dart raster map and MapLibre with vector tiles,
   both run on the phone; the measurements are in the root README. What
   they showed: the better-looking map was the product, not the engine
   (the raster prototype drew the `maastokartta`, the vector one MML's
   lighter tileset), and MapLibre's gestures can be cut down to pan and
   scale-only pinch as DESIGN.md asks **(inferred from the plugin's API;
   the phone runs raised no gesture complaint)**. The cost is a native
   library downloaded at build time, outside Nix and hot reload. `maplibre_native` 0.4.0 runs with one patch of ours,
   applied by `app/flake.nix` (its map waits for the view's metrics
   before it is created) **(verified on the phone, 2026-11-25)**; it is
   headed upstream, see `app/README.md`.

8. **Every version reads every version's saved state.** The app saves
   its state in SQLite (`store/`) as it changes, silently: settings and
   app state (the hue, the map's brightness, its options, its camera,
   saved when the map comes to rest outside RTM's preview, the current
   route and where navigation stands; the app reopens on the main page),
   and navigation data (waypoints and routes), apart so it can be
   exported later. Any build must open a store any
   other build wrote, older or newer, and never damage what it does not
   understand. This is a hard rule, held by these means:

   - **The database holds only what it enforces.** A table has the key
     columns the relational algebra needs (a setting's key, later a
     waypoint's id) and one JSON value or document; every other field
     lives in the JSON. Tables are only ever added (`CREATE TABLE IF NOT
     EXISTS`), nothing gates on a schema version, and a new field is a
     new JSON member with a default.
   - **Reads are tolerant.** A missing value takes the default; an
     unknown key, member or table is ignored.
   - **Writes merge, and write only what changed.** A save is a JSON
     merge patch (`json_patch`) of the values that changed since they
     were read, so members a newer build added stay.
   - **What a build does not understand is off limits.** A value of a
     known field in a form the build cannot read, likely a newer build's,
     is never written: the app does without what it sets and disables
     the keys that would change it (an unknown point type draws a plain
     waypoint, and its `TYPE>` is disabled). Doing less beats failing or
     corrupting the store.
   - **A document's core is forever.** A waypoint's position and a
     route's list of points are written by every version in the same
     form; one that does not read is damage, not a newer format, and
     reads as no waypoint or an empty route. The position is WGS 84
     latitude and longitude in degrees: other grids (MGRS,
     ETRS-TM35FIN) are ways of showing it, converted at the display, and
     a form worth keeping as entered is an added member beside it.
   - **The corpus is the guard.** `app/test/store/corpus/` holds a store
     per format, as SQL, never edited; a test reads every one with the
     current build.

   SQLite is the `sqlite3` package, compiled from the amalgamation the
   flake builds from nixpkgs' SQLite source, on the phone and for the
   tests alike, so nothing is downloaded at build time.

## Repository layout

    app/                 the Flutter app
      lib/advisories/    the EUFD's advisories
      lib/dev/           debug-build aids for the dev loop
      lib/geo/           places on the Earth, the geometry between them, magnetic declination
      lib/location/      the phone's location source
      lib/map/           the engine behind the map widget: style, brightness, picking a tapped waypoint
      lib/modes/         Mode sum type, soft-key layout, transitions
      lib/points/        waypoints and their review window
      lib/routes/        the route, and navigation along it
      lib/store/         the saved state: SQLite, and reading and writing it tolerantly
      lib/tracking/      the tracked position: its events, state and transitions
      lib/ui/            the TSD shell, its soft keys, selection menus, windows and grid
      patches/           our changes to pub packages, applied by flake.nix
      run-hot.sh         the dev loop: hot reload on save, reattach on a dropped link
      test/
    bin/                 laptop tools: pairing the phone with adb, opening adb over Tailscale
    pipeline/            turns official map data into the PMTiles the app reads

## Cross-cutting

- **License.** The app is AGPL-3.0, so GPL-3.0 and more permissive
  dependencies are fine; every dependency's license is still checked
  before it is added.
- **Testing.** The domain code (geo, points, routes, modes, tracking,
  advisories): the pure functions tested as data; declination against
  the World Magnetic Model's published test values. Shell and soft keys: widget tests for boxing, inverse video, key
  positions and the gestures of the selection menus and route window.
