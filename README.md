# chartta

A trip planning app for multi-day hiking. First target: a class of wilderness
guide trainees. Nothing of that exists yet.

## Status: picking an architecture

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

## Phone setup shared by the prototypes

Everything needs the phone and the laptop on the same network. Same Wi-Fi
works; Tailscale on both works from anywhere (laptop: `100.68.0.118`).

Anything that pushes an APK over `adb` (Flutter, and a future Capacitor or
native build) also needs one of:

- **Wireless debugging** (Android 11+): Settings, Developer options, Wireless
  debugging, "Pair device with pairing code", then on the laptop
  `adb pair <phone-ip>:<pair-port>` and `adb connect <phone-ip>:<port>`. No
  udev rules needed.
- **USB debugging**: NixOS needs `programs.adb.enable = true;` and the user in
  the `adbusers` group, or adb reports "no permissions". Neither is in place on
  this machine yet.
