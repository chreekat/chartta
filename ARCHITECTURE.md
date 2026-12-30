# Chartta: architecture

A living document. It holds only the decisions that ripple widely, each
with its reason. What the code does is documented in the code; when the
two disagree, fix whichever is wrong. [VISION.md](VISION.md) has the
goals; [DESIGN.md](DESIGN.md) the UI language.

Claims are tagged **(verified)** when checked against documentation, a
build or the phone, and **(inferred)** when they follow from how the
pieces are known to work.

## Problem

A trekking map app lives or dies on three things: the map data it shows,
whether it keeps working with no network, and whether its controls can be
operated without thought. The architecture has to make offline the normal
path, keep official map data cheap to serve, and give the UI full control
over gestures so the design language in DESIGN.md is enforceable.

## Decisions

1. **Flutter, Dart, Android first.** One language for the UI and the
   logic behind it, hot reload, widget tests, and a self-contained Nix
   toolchain. The root README keeps the comparison that picked it.

2. **Web Mercator (EPSG:3857) inside the app.** MML serves its tiles in
   it **(verified)**, and every mapping library speaks it natively.

3. **MML data, repackaged by us; the app never talks to MML.** The data
   is under CC BY 4.0 and the interface's terms do not restrict
   redistribution **(verified 2026-11-25)**, but its personal API key
   cannot ship inside an app. So `pipeline/` alone talks to MML, and is a
   component in its own right: where new regions plug in.

   The map is first the raster `maastokartta` as MML renders it, the
   official symbology with no style work, and then vector tiles the
   pipeline builds from MML's topographic database, styled to read like
   it. MML's own vector tileset carries less content than the raster
   **(verified 2026-11-24)**, so it is not that product.

4. **The map is drawn from the phone alone.** It lies on the
   phone in sheets, each an archive: one is an overview of the world, the
   others lie over it with the detail of a place. A display that needs a sheet the phone lacks has it fetched,
   whole and to keep, while the map draws what there is: rendering never
   waits on the network. Where a sheet is not to be had, an advisory
   says so.

5. **Modes are a sum type.** The TSD page model is a state machine: each
   mode carries the state it needs and nothing else, everything a mode
   decides is a pure function of it, and a key press is a pure transition
   to the next mode and a description of what the map must do. This is
   where muscle memory is enforceable: the functions are testable, and
   their output is the layout.

6. **Plain Dart for state and dependencies.** State lives in the widget
   that owns it; no dependency-injection or state-management framework
   until plain Dart hurts. The domain code imports neither Flutter nor
   MapLibre and names no engine's coordinate type, so it can grow without
   the engine; conversion happens at the edge.

7. **MapLibre Native via the `maplibre` Flutter package.** The map ends
   in vector tiles of our own, MapLibre is the one candidate that draws
   them, and it draws the raster today. Its gestures can be cut down as
   DESIGN.md asks **(inferred from the plugin's API)**. The cost is a
   native library downloaded at build time, outside Nix and hot reload,
   and a patch of ours (`app/README.md`). The root README has the
   prototypes' measurements.

8. **Every version reads every version's saved state.** Any build must
   open a store any other build wrote, older or newer, and never damage
   what it does not understand. So the store only ever grows, reads
   tolerate what is missing or unknown, writes merge only what changed,
   and where a build cannot read a value it does less instead of
   failing or overwriting. A corpus of stores, one per format and never
   edited, is read by the tests. `app/lib/store/` has the means.

## Repository layout

    app/        the Flutter app
    chart/      serves the app its archives, as chart.chartta.fi
    bin/        laptop tools for reaching the phone
    pipeline/   turns official map data into the archives the app reads

## Cross-cutting

- **License.** The app is [AGPL-3.0](LICENSE), so GPL-3.0 and more permissive
  dependencies are fine; every dependency's license is still checked
  before it is added.
- **Testing.** The domain code is pure functions, tested as data; the
  shell and soft keys by widget tests.
