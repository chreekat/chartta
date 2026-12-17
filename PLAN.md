# Plan: a Haskell core behind a native shell

A living document. It says how chartta's prototype is rebuilt with every
decision in Haskell and only drawing and device access in native code.
[ARCHITECTURE.md](ARCHITECTURE.md) describes the Flutter app this is
measured against; it is rewritten when this prototype replaces that one.

Claims are tagged **(verified)** or **(inferred)** as in ARCHITECTURE.md.

## Context and problem

The app's logic is already a pure core by design (ARCHITECTURE.md,
decisions 5 and 6): modes as a sum type, transitions as pure functions,
state held in one place. It is written in Dart because Flutter draws the
UI. The owner writes Haskell, and Dart's types hold the design less
firmly than Haskell's would. Flutter also puts its own widgets between
the app and the platform: the map is a platform view, the keyboard and
text entry are emulated, and one plugin runs on a patch of ours.

## Goals

- Everything the app decides is Haskell: modes, soft-key layout, windows'
  text, navigation, tracking, advisories, the saved state and its
  compatibility rules.
- The native code holds no decision. It draws what the core describes,
  turns touches and device events into the core's events, and performs
  the effects the core asks for.
- The toolchain, GHC for the phone included, is pinned by `flake.lock`.
- The core is developed and tested on the laptop, with no phone and no
  emulator.
- The prototype does on the phone what the Flutter app does today.

## Non-goals

- iOS. The boundary is a C ABI so that a Swift shell can follow; none is
  built.
- New features, or changes to DESIGN.md's language.
- Replacing the Flutter app in place. `app/` stays as the reference
  until the prototype matches it on the phone.
- Hot reload on the phone. The loop for logic is `cabal test` on the
  laptop.

## Design

### The backend: GHC's native code generator, targeting Android

`pkgsCross.aarch64-android-prebuilt.haskellPackages` from the nixpkgs
`app/flake.lock` already pins: GHC 9.10.3 cross-compiling to
`aarch64-unknown-linux-android` with the NDK's clang and bionic. No
binary cache has it; the first build compiles GHC, about an hour on four
cores, and then aeson, direct-sqlite and the rest **(verified: all
build)**. `android/core.nix` has GHC link the core, everything it
depends on and its runtime into one shared library,
`libchartta-core.so`, with the JNI entry point in `core/cbits/jni.c`;
Cabal builds no foreign library for Android **(verified)**. GMP rides
beside it as `libgmp.so`. The shell loads it over JNI **(inferred: the
library has the symbols and no text relocations; it has not run on a
phone)**.

The cabal file's `cabal-version` is 3.12, the newest that GHC 9.10's
own Cabal reads.

No Template Haskell in the core or what it depends on: a cross GHC has
no way to run splices without an emulator.

### The boundary: events in, a screen out

    core/      chartta-core: the library, its tests, the C exports
    android/   the shell: Kotlin, Jetpack Compose, MapLibre Native

The core is one state machine, as architecture-defaults asks of
anything with a life:

    update :: Now -> Event -> Model -> (Model, [Effect])
    view   :: Now -> Model -> Screen

- `Model` is what `MapPage` holds today: the mode, waypoints, routes,
  navigation, tracking, closing, advisories cleared, brightness, hue,
  camera.
- `Event` is what happens: a soft key pressed, the map tapped at a
  place (with the waypoint under the finger, if any), a fix, the
  clock's tick, the camera at rest, text entered, a row chosen.
- `Effect` is what only the device can do: move the camera, ask for a
  fix. Saving is not an effect: the core writes its own SQLite file.
- `Screen` is what to draw, as data: each soft key's slot, label and
  format (boxed, inverse, arrow, disabled); each window's lines; the
  marks on the map; the map's style.

Across the C ABI both directions are JSON, through one function,
`chartta_dispatch`: a message to start the app over a store and an
archive, then one message per event, each answered with the screen and
the effects.

The core keeps the `Model` in an `MVar`; the shell keeps nothing but
the last `Screen`. JSON because both sides have it for free and the
traffic is a few events a second.

What stays native, because it is the platform's: gesture recognition
and its physics (a list following the finger, a flick's glide), text
measuring, the MapLibre view and hit-testing on it, the location
provider, the keyboard. A gesture's *meaning* is the core's: the shell
reports "row 3 chosen", not what follows from it.

### The shell

Kotlin with Jetpack Compose for the chrome and MapLibre Native's
Android SDK for the map, the same engine as today without the Flutter
plugin and its patch. Location from the platform's `LocationManager`,
no Play Services.

### Tests

The Dart tests are the specification: each is ported with its module,
same names, same expected values. Structure-building functions get a
property each. The corpus of saved stores (`app/test/store/corpus/`)
is read in place by the Haskell tests, so both apps are held to the
same files. The shell gets no unit tests while it holds no decisions;
what it does is checked on the phone.

## Alternatives considered

- **GHC's WebAssembly backend, run in a WASM runtime in the app.** One
  artifact for every platform and a healthier cross-compiler, but it
  puts an interpreter or a JIT and its JNI glue between the shell and
  the core, and `direct-sqlite` and threads are harder there. The
  boundary above does not depend on the choice, so this is the fallback
  if the Android cross-compiler proves fragile.
- **GHC's JavaScript backend in a WebView.** In the binary cache, but
  the UI would be a web page, which the first prototypes already
  rejected.
- **`pkgsCross.aarch64-android`, nixpkgs' from-source Android
  toolchain.** No NDK, but its compiler-rt does not build at the pinned
  revision **(verified)**.
- **A Haskell UI framework (Hatter, Miso Native).** They own the shell
  too; this plan wants the shell idiomatic to the platform and small
  enough to rewrite per platform.
- **A typed binary encoding across the boundary.** Faster and checked
  on both sides, but a second schema to keep; not worth it at this
  traffic.

## Cross-cutting

- **Saved state.** The core reads and writes the same SQLite file in
  the same form as the Flutter app (ARCHITECTURE.md, decision 8), so
  either app opens the other's store.
- **Build time and size.** The cross GHC is a one-time build of about
  an hour. `libchartta-core.so` is 53 MB stripped and the debug APK
  108 MB **(verified)**: nothing is linked by section yet, so the whole
  of every dependency is in it. Cutting that down is its own step.
- **License.** GHC's runtime and the Hackage dependencies are BSD-style;
  MapLibre Native is BSD-2. All fit the AGPL.
- **Version bounds.** The cabal file carries none yet; nixpkgs' package
  set decides. The owner sets them.

## Milestones

Each ends in something to show. Steps are a few commits each.

### 1. The domain, in Haskell, on the laptop

Demo: `cabal test` passes every ported Dart test.

1. The package, its flake and dev shell; places and geometry.
2. Declination, tracking, advisories, waypoints, routes, navigation,
   closing, the review window.
3. The store and the corpus.
4. Modes: the sum type, soft keys, `step`, the edits, the windows.
5. Settings and navigation documents.

### 2. A tracer bullet through every layer

Demo: an APK built by Nix shows the map archive with the main page's
soft keys, drawn by Compose from the core's `Screen`; pressing `N-UP`
boxes it and turns the map.

1. `Model`, `Event`, `update`, `view` for the map page's own keys.
2. The C exports and the JSON forms of `Event` and `Screen`.
3. The core cross-compiled to `libchartta-core.so` by the flake.
4. The Kotlin shell: load the library, draw soft keys, host MapLibre.

### 3. The whole app loop in the core

Demo: on the laptop, a scripted session of events (drop a waypoint,
name it, build a route, walk it with fixes) yields the expected
screens and leaves the expected store.

1. `update` for every event `MapPage` handles; effects for the camera
   and for fixes.
2. Saving as the model changes; opening a store on start.
3. `view` for every window, menu and map mark.

### 4. The whole shell

Demo: the prototype beside the Flutter app on the phone, the same
store in both, indistinguishable in use.

1. Windows and the status lines.
2. Selection menus and the route window, with their gestures.
3. Map marks: waypoints, route, chevrons, ownship, accuracy.
4. Location, the clock, the keyboard.
5. Brightness and hue.

### 5. The pipeline in Haskell

Demo: `cabal run crawl` builds the same archive `dart run bin/crawl.dart`
does.

1. Tiles, the MML client, the archive writer, the crawl.
