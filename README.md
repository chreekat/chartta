# chartta

A trip planning app for multi-day hiking. First target: a class of wilderness
guide trainees. Nothing of that exists yet.

[VISION.md](VISION.md) says what chartta is for, [DESIGN.md](DESIGN.md)
how it looks and handles, [ARCHITECTURE.md](ARCHITECTURE.md) how it is
built.

## Status: Flutter chosen, map engine next

Flutter won the framework bake-off below; the next decision, which map
engine, is laid out in ARCHITECTURE.md.

`proto/` holds the same toy app built three ways: a fake topo map and one
button that shows or hides a "you are here" marker. Each prototype is a
self-contained Nix flake with its own README describing the loop from "edit
source" to "see it on the phone".

| | Language | Loop to phone | Laptop toolchain | Output |
|---|---|---|---|---|
| [`proto/web`](proto/web) | JS, HTML, CSS | save, page reloads | Node | URL, home-screen shortcut |
| [`proto/expo`](proto/expo) | TypeScript, React Native | save, app reloads in Expo Go | Node | later: APK via prebuild or EAS |
| [`proto/flutter`](proto/flutter) | Dart | save, `r` in terminal, hot reload | Flutter, Android SDK, JDK | APK |

The phone is Android. iOS is not a target while the dev machine is Linux.

Measured on this machine on 2026-11-05, without a phone, so nothing on the
device side is verified yet. Each prototype's README says exactly what was.

| | Cold toolchain (`nix develop`, first time) | Toolchain closure | Rebuild after a one-line edit | Phone needs |
|---|---|---|---|---|
| web | under a minute after nixpkgs is fetched | Node | instant, page reloads itself | a browser |
| expo | 8 min (default shell); 52 min with the Android SDK shell | Node; SDK shell adds ~5 GiB | 85 ms to serve the new bundle | Expo Go from the Play Store |
| flutter | 66 min, plus 14 min for the first Gradle run | 6.35 GiB | 27 s for a debug APK; hot reload untested | developer options, adb pairing |

Expo and Flutter both hit the same NixOS wall: the Android SDK in the Nix
store is read-only, and Gradle's reflex when a component is missing is to
download it in place. Every missing piece is one failed build and one more
line in `composeAndroidPackages`. The web prototype never meets Gradle until
it is wrapped in Capacitor.

Not prototyped: native Kotlin with Jetpack Compose (the baseline everything
above abstracts over), and the Haskell options, Hatter and Miso Native, which
are young enough that they went into someday/maybe instead.

## Phone setup shared by the prototypes

Everything needs the phone and the laptop on the same network. Same Wi-Fi
works; Tailscale on both works from anywhere (laptop: `100.68.0.118`).

Anything that pushes an APK over `adb` needs the laptop set up once
(`nixos/mods/android-dev.nix` in the dotfiles does all of it) and then one
of:

- **Wireless debugging** (Android 11+): Settings, Developer options, Wireless
  debugging. Pair once with "Pair device with pairing code" and
  `adb pair <ip>:<pairing-port>`. After that, whenever wireless debugging is
  on and the phone is on the same Wi-Fi, adb finds it by itself and
  `flutter devices` lists it. Over Tailscale there is no discovery: read the
  address on that screen and `adb connect <ip>:<port>` each time.
- **USB debugging**: plug in, accept the prompt on the phone.
