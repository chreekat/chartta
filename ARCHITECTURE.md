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

1. **Haskell, built with katdroid, Android first.** One language for what
   the app shows and the logic behind it, a saved edit running on the phone
   in about a second, and a toolchain that is all in Nix and free to
   redistribute. What only Android can do is a few small Java classes.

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
   waits on the network. A newer one replaces it only once whole, and
   comes only over a network that isn't paid for by the byte. Where a sheet is not to be had, an advisory
   says so.

5. **Modes are a sum type.** The TSD page model is a state machine: each
   mode carries the state it needs and nothing else, everything a mode
   decides is a pure function of it, and a key press is a pure transition
   to the next mode and a description of what the map must do. This is
   where muscle memory is enforceable: the functions are testable, and
   their output is the layout.

6. **A pure core with a thin Android edge.** The core is one state and a
   pure step: an event in, the next state and the effects out. What is on
   the screen is another pure function of the state: the soft keys and
   windows are a drawing that Haskell computes, as data, and one Java view
   plays it back. The edge turns Android's calls into events and performs
   the effects. So all that the app decides is tested without a phone. The
   cost is that screen readers see none of the keys, and that text is of a
   fixed size, whatever Android's font size setting says.

7. **MapLibre's Android library, called from Haskell.** The map ends in
   vector tiles of our own, MapLibre draws them and the raster, and it is as
   smooth as its Flutter package was **(verified on the phone,
   2026-12-31)**. All its gestures are off: the core owns the camera, so
   that DESIGN.md's gestures are the only ones. What is tied to a place, such
   as waypoints, labels and routes, is a layer of the map, as Android views
   come off it in a fast swipe **(verified)**. Nix builds the app with it.

8. **Every version reads every version's saved state.** Any build must
   open a store any other build wrote, older or newer, and never damage
   what it does not understand. So the store only ever grows, reads
   tolerate what is missing or unknown, writes merge only what changed,
   and where a build cannot read a value it does less instead of
   failing or overwriting. A corpus of stores, one per format and never
   edited, is read by the tests. `Chartta.Store`, `Chartta.Settings` and
   `Chartta.Documents` have the means.

## Repository layout

    app/        the app
    chart/      serves the app its archives, as chart.chartta.fi
    bin/        laptop tools for reaching the phone
    pipeline/   turns official map data into the archives the app reads

## Cross-cutting

- **License.** The app is [AGPL-3.0](LICENSE), so GPL-3.0 and more permissive
  dependencies are fine; every dependency's license is still checked
  before it is added.
- **Testing.** The core is pure functions, tested as data, its screen and
  touches too. What only a phone can show is checked on one.
