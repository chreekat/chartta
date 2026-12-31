# chartta

A trip planning app for multi-day hiking. First target: a class of wilderness
guide trainees. Nothing of that exists yet.

[VISION.md](VISION.md) says what chartta is for, [DESIGN.md](DESIGN.md)
the principles it looks and handles by, [ARCHITECTURE.md](ARCHITECTURE.md) how it is
built.
[PLAN.md](PLAN.md) is the plan to build the app anew in Haskell.

## Status

`app/` shows an OpenStreetMap overview of the world, and over it, where
`pipeline/` has built one, a detailed map that it fetches as the map is
zoomed in: today MML's raster `maastokartta` of one test area. The code
and its tests describe what the app does.
The app never talks to MML and no build carries the API key; the key is
used only by the pipeline, on the laptop.

## Running it

You need an x86_64 Linux laptop with Nix (flakes enabled) and an Android
phone, 11 or newer. Each of `app/` and `pipeline/` is a Nix flake with a
dev shell, which brings everything else, adb and the Android SDK included:
`direnv allow` in the directory, or `nix develop path:.`. The first
`app/` shell takes about an hour to build and 6–7 GiB of disk.

The detailed map of the test area (Pallas-Yllästunturi) is built from
MML's API with your own API key: register for one, free, at
[maanmittauslaitos.fi](https://www.maanmittauslaitos.fi/en/rajapinnat/api-avaimen-ohje),
and put it in the git-ignored file `.maanmittauslaitos` at the repository
root. Then:

```sh
cd pipeline
dart run bin/crawl.dart --out out --key-file ../.maanmittauslaitos --zoom 0-13
dart run bin/elevation.dart --out out     # the area's elevations; needs no key
dart run bin/overview.dart                # the overview of the world; needs no key
dart run bin/sheets.dart --out out/sheets --map out/pallas.pmtiles --elevation out/pallas-elevation.pmtiles
# The overview's contours:
dart run bin/elevation.dart --out out --name world --grid 0
dart run bin/contours.dart --out out/sheets --elevation out/world-elevation.pmtiles --grid 0
# Where the map is OpenStreetMap's, which has none, its contours too:
# dart run bin/contours.dart --out out/sheets --elevation out/<name>-elevation.pmtiles --bbox=<its bbox>
```

The app fetches the sheets from the service in `chart/`; [its
README](chart/README.md) says how to run that on the laptop, as it is not
deployed yet, and the app with it. Without it, `cd app && flutter run`
shows no map.

Tests: `flutter test` in `app/`, `dart test` in `pipeline/`.

### The Haskell app

`haskell/` is the new app, as far as [PLAN.md](PLAN.md) has come: it draws
the map, fetches it, works the map's own keys and follows the phone's position. It installs beside `app/`, as
"chartta hs", and shares nothing with it. In that directory:

```sh
nix build                              # the APK, at ./result
nix run .#ghcid src                    # runs each saved edit on the phone, in "chartta hs" of its own
nix run .#quick src                    # compiles what changed and installs it
nix develop -c cabal test              # the core, without a phone
nix flake check                        # the same, the format and the typeface's measures
git config core.hooksPath .githooks    # has git check the format too
```

It fetches sheets from the service that a file on the phone names, with the
key to show there. The key is its holder's own, so it stays out of the APK.
For the service on this machine ([chart/](chart/README.md)), once the app has
been opened:

```sh
echo '{"url": "http://localhost:8787", "key": "secret"}' > chart.json
adb push chart.json /sdcard/Android/data/net.chreekat.chartta.haskell/files/
adb reverse tcp:8787 tcp:8787
adb shell am force-stop net.chreekat.chartta.haskell    # it reads the file as it starts
```

To replace the Flutter app and go on with its data, the update must be signed
with the key that the installed one is signed with. That is the debug key of
the machine that built it, whose password everyone knows:

```sh
nix run .#update-sign -- --ks ~/.android/debug.keystore --ks-pass pass:android --out chartta.apk
nix run .#check-store -- chartta.sqlite    # whether the app understands all of a copy of the data
```

Without `chart.json` it fetches nothing, and draws the sheets it has, or
those that adb puts beside the file:

```sh
adb push out/sheets /sdcard/Android/data/net.chreekat.chartta.haskell/files/maps/1
```

`src/Chartta` is the core: pure functions, the store and the search for
sheets, tested on this machine. `src/App.hs`, `src/Phone` and `java/` are what
needs Android. An event goes through `Chartta.State`, and what is to be
drawn comes back as data, from `Chartta.Shell`.

## Phone setup

Pairing and wireless debugging need the phone and the laptop on the same
Wi-Fi: adb finds the phone through its mDNS advertisement, which
Tailscale does not carry. Away from it, adb reaches the phone over
Tailscale: on the same Wi-Fi, `bin/phone tcpip` opens adb's port 5555
until the phone reboots; then `adb connect <tailnet name or address>:5555`.
Over mobile data, keep to hot reloads: a fresh launch installs the whole
debug APK, about 180 MiB.

The laptop's firewall must let in mDNS replies, UDP port 5353 (on
NixOS: `networking.firewall.allowedUDPPorts = [ 5353 ];`). Don't install
adb system-wide: one of another version restarts the dev shell's adb
server.

On the phone, turn on Developer options (Settings, About phone, tap Build
number seven times), then Settings, System, Developer options, Wireless
debugging. Pair once: "Pair device with pairing code" on
the phone, then `bin/phone pair <code>` from a dev shell. After that adb
connects by itself whenever wireless debugging is on; the phone turns it
off while it sleeps, and the port changes each time, so `adb mdns
services` then `adb connect <ip:port>` brings it back.

## How Flutter and MapLibre were chosen

Three throwaway prototypes of the same toy app (a fake map and one button)
picked the framework, measured on 2026-11-05:

| | Language | Loop to phone | Laptop toolchain | Output |
|---|---|---|---|---|
| web | JS, HTML, CSS | save, page reloads | Node | URL, home-screen shortcut |
| Expo | TypeScript, React Native | save, app reloads in Expo Go | Node | later: APK via prebuild or EAS |
| Flutter | Dart | save, hot reload | Flutter, Android SDK, JDK | APK |

Flutter's toolchain cost an hour to build the first time (6.35 GiB in the
Nix store) and 27 s per debug APK after that; Expo and Flutter both hit
the same NixOS wall, the read-only Android SDK that Gradle wants to add
to, one missing piece per failed build. Not prototyped: native Kotlin
with Jetpack Compose, and the Haskell options Hatter and Miso Native,
young enough to go into someday/maybe.

Two more prototypes, both run on the phone, picked the map engine on
2026-11-24: a pure-Dart raster map (flutter_map) drawing the
`maastokartta`, and MapLibre drawing MML's vector tiles.

| | flutter_map, raster `maastokartta` | MapLibre, MML vector tiles |
|---|---|---|
| Test area on disk | 331 MB for zoom 8 to 15 (8 to 14: 113 MB); zoom 16 would add ~830 MB | 75 MB for zoom 8 to 14, the source's maximum, plus 1.5 MB glyphs |
| Map look | the printed map, as is | MML's style for its topographic database; contours |
| Rotation gesture off, pinch kept | yes, pure Dart; pinch zoom anchors to the pinch point only with two-finger pan also on | yes, gestures recognised in Dart |
| Labels when rotated | rotate with the map | point labels stay upright |
| Tap to identify a hut | impossible | yes |
| Native code in the tree | none; one plugin pulls in a C build for one directory lookup | MapLibre Native, downloaded prebuilt at build time from GitHub, outside Nix |
| Incremental debug build | 1.5 min under load, against 27 s for a bare app | 4 min |
| Release APK | 50 MB | 75 MB |
| Dependency risk | flutter_map 8, mature | `maplibre` 0.4, API rewritten days before |

The two looked the same apart from the data; the better map was the
product, not the engine, and only MapLibre draws the vector tiles the
product ends in (ARCHITECTURE.md, decisions 3 and 7).

## License

© 2026 Bryan Richter. chartta is free software under the
[GNU Affero General Public License, version 3](LICENSE). The maps,
elevations and lettering it shows have licenses of their own, listed in
the app under UTIL.
