# Chartta: architecture

A living document. It commits early to the decisions that ripple widely
and names what is still open. When code and this document disagree, fix
whichever is wrong. [VISION.md](VISION.md) has the goals; [DESIGN.md](DESIGN.md)
the UI language.

Claims are tagged **(verified)** when checked against documentation, a
build or the phone, **(inferred)** when they follow from how the pieces
are known to work, and **(open)** when still to be settled.

## Problem

A trekking map app lives or dies on three things: the map data it shows,
whether it keeps working with no network, and whether its controls can be
operated without thought. The architecture has to make offline the normal
path, keep Finland's official map data cheap to serve, and give the UI full
control over gestures so the design language in DESIGN.md is actually
enforceable.

## Goals

- The map, plans, and recorded tracks are all readable with the radio off.
- Finnish topographic map from the National Land Survey (Maanmittauslaitos,
  MML), in the look Finnish trekkers know.
- The UI layer owns every gesture, so an unwanted gesture can be made to do
  nothing.
- Per-user running cost near zero: no server in the loop for the core use.
- A pure, unit-tested domain core: geodesy, trip arithmetic, mode
  transitions.

## Non-goals (for now)

- iOS. The toolchain is Linux; Flutter keeps the door open.
- Sync, sharing, accounts. Designed around, not built.
- Routing on a trail graph, elevation profiles, weather. Later features
  that this architecture must not block, nothing more.
- Payments. Play Billing when there is something to sell.

## Decisions committed to

1. **Flutter, Dart, Android first.** Picked after three throwaway
   prototypes (the root README keeps the comparison). One language for UI and domain, hot
   reload, widget tests, and a self-contained Nix toolchain.

2. **Web Mercator (EPSG:3857) inside the app.** MML serves both its raster
   and vector tiles in the `WGS84_Pseudo-Mercator` tile matrix set as well
   as in ETRS-TM35FIN **(verified)**. Every mapping library speaks
   Mercator natively; ETRS-TM35FIN appears only as a coordinate *display*
   format in the status row, and later as a grid overlay drawn on top.

3. **MML data, repackaged by us; the app never talks to MML.** MML's open
   interface serves the raster topographic map (`maastokartta`) over WMTS
   and topographic-database vector tiles (MVT 2.1) with MML's own Mapbox
   GL styles, free under MML's open data license but behind a personal
   API key **(verified: endpoints, key, formats)**. A personal key cannot
   ship inside an app, and a proxy would put a server in the loop for
   every tile. So no build of the app carries the key or names an MML
   address; `pipeline/` alone talks to MML. A scheduled job of ours
   fetches each MML edition once,
   from the open interface or from MML's bulk file download service
   **(inferred: the file service exists and carries the raster map and
   the topographic database)**, and writes one PMTiles archive per map
   product onto static object storage. PMTiles is a single file read by
   HTTP range requests, so AREAS fetches exactly the byte ranges of the
   chosen area from a static host, with no server code and no key at all
   **(inferred from the PMTiles spec)**. The personal key is used only by
   that job and by developers. Prerequisite before the AREAS feature
   ships: read the open interface terms and the CC 4.0 license page for
   anything restricting bulk download or redistribution **(open; CC BY
   itself permits redistribution with attribution)**.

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
   store, full stop. Filling that store is a separate, explicit activity:
   the AREAS mode downloads a bounding box over a zoom range, and the
   store may also opportunistically keep tiles fetched while browsing
   online. Rendering never blocks on the network, and never issues a
   request on its own.

5. **Modes are a sum type.** The TSD page/phase model from DESIGN.md is a
   state machine. `Mode` is a Dart sealed class; each variant carries the
   state that mode needs and nothing else. The soft-key layout is a pure
   function `Mode -> List<SoftKey>`, and each key's action is a pure
   transition `(Mode, Action) -> Mode` plus an effect description. This
   is where muscle memory is enforceable: the function is testable and
   its output is the layout.

6. **Plain Dart for state and dependencies.** `ChangeNotifier` and
   `ValueListenable` from the framework; dependencies (tile store,
   database, location source) passed as constructor arguments. No
   dependency-injection or state-management framework until plain Dart
   hurts.

7. **SQLite for everything stored.** One database for trips, waypoints,
   recorded tracks, and downloaded-area bookkeeping; tiles in a second
   database or in the same one under their own table **(open: size and
   vacuum behavior)**. Singular table names. Raw SQL for anything beyond
   single-table CRUD. The `drift` package if its typed `.drift` SQL files
   pull their weight, the `sqlite3` package otherwise **(open)**.

8. **A domain library with no Flutter imports.** `lib/domain/`: geodesy
   (distance, bearing, ascent), trip arithmetic (leg lengths, time
   estimates), coordinate formatting (WGS84 degrees, ETRS-TM35FIN),
   mode transitions. Unit and property tested. Everything else is a thin
   shell around it.

9. **Structured logging, one event per unit of work.** JSON lines through a
   single logger; nothing in domain code. Crash reporting is a later,
   explicit, opt-in addition.

10. **MapLibre Native via the `maplibre` Flutter package.** The map
    products end in vector tiles of our own, and MapLibre is the one
    candidate that draws them; it draws the raster `maastokartta` today,
    so starting raster costs nothing. Decided from two throwaway
    prototypes, a pure-Dart raster map and MapLibre with vector tiles,
    both run on the phone; the measurements are in the root README. What they showed:
    the better-looking map was the product, not the engine (the raster
    prototype drew the `maastokartta`, the vector one MML's lighter
    tileset); MapLibre's gestures can be cut down to pan and scale-only
    pinch as DESIGN.md asks **(inferred from the plugin's API; the phone
    runs raised no gesture complaint)**; feature picking is a plugin
    call there **(not yet seen on the phone)** and impossible with
    raster. The cost is a native
    library downloaded at build time, outside Nix and hot reload.
    `maplibre_native` 0.4.0 runs with one patch of ours, applied by
    `app/flake.nix` (its map waits for the view's metrics before it is
    created) **(verified on the phone, 2026-11-25)**; it is headed
    upstream, see `app/README.md`.

## Repository layout

    app/                 the Flutter app
      lib/domain/        pure Dart, no Flutter imports
      lib/map/           the engine behind the map widget, tile store
      lib/location/      where the phone is
      lib/modes/         Mode sum type, soft-key layout, transitions
      lib/ui/            the TSD shell: status row, columns, mode row
      patches/           our changes to pub packages, applied by flake.nix
      test/
    pipeline/            turns official map data into the PMTiles the app reads

## Cross-cutting

- **License exposure.** MML attribution shown as DESIGN.md says. The app
  is AGPL-3.0, so GPL-3.0 and more permissive dependencies are fine; every
  dependency's license is still checked before it is added.
- **Battery.** Rendering from local tiles and reading GPS at a chosen
  interval are the only ongoing costs. Track recording in TRIP mode is the
  one background activity and needs a foreground service on Android.
- **Data volume.** Area downloads are the only large transfers and happen
  only on the user's explicit action, with the size shown first. They
  come from static storage with cheap or free egress, the one running
  cost per user.
- **Map edition refresh.** One out-of-process job per MML edition
  rebuilds the archives and uploads them beside the old ones; the app
  learns about a new edition from a small static index file. Old editions
  stay until no supported app version reads them.
- **Privacy.** Position never leaves the phone. No account, no telemetry.
- **Testing.** Domain: unit and property tests. Modes: the layout function
  and transitions tested as data. Shell: widget tests for boxing and key
  positions. Device: a manual checklist run on the real phone per release
  until there is something worth automating.
