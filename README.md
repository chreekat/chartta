# chartta

A trip planning app for multi-day hiking. First target: a class of wilderness
guide trainees. Nothing of that exists yet.

[VISION.md](VISION.md) says what chartta is for, [DESIGN.md](DESIGN.md)
the principles it looks and handles by, [ARCHITECTURE.md](ARCHITECTURE.md) how it is
built.

## Status

`app/` shows MML's raster `maastokartta` on the phone from an archive that
`pipeline/` built. The code and its tests describe what the app does.
The app never talks to MML and no build carries the API key; the key is
used only by the pipeline, on the laptop.

## Running it

You need an x86_64 Linux laptop with Nix (flakes enabled) and an Android
phone, 11 or newer. Each of `app/` and `pipeline/` is a Nix flake with a
dev shell, which brings everything else, adb and the Android SDK included:
`direnv allow` in the directory, or `nix develop path:.`. The first
`app/` shell takes about an hour to build and 6–7 GiB of disk.

The app shows a map archive that `pipeline/` builds from MML's API. Either
get `pallas.pmtiles` from someone who has built it, or build it yourself
with your own MML API key: register for one, free, at
[maanmittauslaitos.fi](https://www.maanmittauslaitos.fi/en/rajapinnat/api-avaimen-ohje),
and put it in the git-ignored file `.maanmittauslaitos` at the repository
root. Then build the test area (Pallas-Yllästunturi):

```sh
cd pipeline
dart run bin/crawl.dart --out out --key-file ../.maanmittauslaitos --zoom 0-13
```

Put it where the app looks for it, and run the app:

```sh
adb push pipeline/out/pallas.pmtiles /sdcard/Android/data/net.chreekat.chartta/files/maastokartta.pmtiles
cd app && ./run-hot.sh     # flutter run, hot reloading on save
```

The app says `NO MAP AT <path>` until the archive is there. The directory
exists once the app has run once. Over a flaky Wi-Fi link, `adb push`
loses the file silently: split it, push the parts, compare checksums, and
join them with `cat` on the phone.

Tests: `flutter test` in `app/`, `dart test` in `pipeline/`.

## The Haskell prototype

[PLAN.md](PLAN.md) plans the same app with every decision in Haskell
(`core/`) behind a shell of Kotlin (`android/`). The root flake brings
both toolchains: `nix develop path:.`, the first time building a GHC
that cross-compiles to Android, about an hour.

```sh
cd core && cabal test          # the core, on the laptop
cd android && ./link-core.sh   # the core, built for the phone
gradle assembleDebug && adb install -r app/build/outputs/apk/debug/app-debug.apk
adb push ../pipeline/out/pallas.pmtiles /sdcard/Android/data/net.chreekat.chartta.core/files/maastokartta.pmtiles
```

It installs beside the Flutter app, as `chartta core`. The core passes
the Flutter app's tests, ported; the APK builds; nothing of it has run
on a phone yet.

## Phone setup

Pairing and wireless debugging need the phone and the laptop on the same
Wi-Fi: adb finds the phone through its mDNS advertisement, which
Tailscale does not carry. Away from it, `app/run-hot.sh` reaches the phone
over Tailscale instead; see `app/README.md`.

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
| Map look | the printed map, as is | MML's style for its topographic database; contours from zoom 11 |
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
