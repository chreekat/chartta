# app

The chartta Flutter app. The root README says how to run it.

## What's here

- `flake.nix` / `flake.lock` / `.envrc`: the dev shell: Flutter, the Android
  SDK (platforms 36 and 35, build tools, NDK, CMake; all pinned, since AGP
  cannot add to the Nix store), JDK 17, watchexec for `run-hot.sh`.
- `patches/`: our changes to pub packages. `flake.nix` fetches each
  package's archive from pub.dev, applies its patches, and the dev shell
  copies the result to `vendor/` (git-ignored; a copy, because Gradle
  needs a plugin's directory writable). `pubspec_overrides.yaml` points
  pub at the copy. One patch today: `maplibre_native` creates its map only
  once Flutter has the view's metrics, see the comment in the patch. Not
  reported upstream yet (not in the plugin's issue tracker as of
  2026-11-25); the report to file is the `.upstream.md` beside the patch. Behind it is a rule of the C library: a map's scale factor
  is fixed when the map is created, so a device pixel ratio that changes
  while a map lives is not followed either, by the patch or by the plugin.
- `lib/modes/`: the mode and its soft keys as data (ARCHITECTURE.md,
  decision 5). `lib/map/`: the MapLibre widget and the style that reads
  the archive. `lib/ui/`: the soft key and the shell. Tests in `test/`.
- `run-hot.sh`: `flutter run`, hot reloading on save, reattaching to the
  running app when the link drops, by the VM service address the debug
  build notes in its files directory (`lib/dev/service_note.dart`). It finds the phone over wireless
  debugging, or over Tailscale at `$CHARTTA_PHONE` (its tailnet name or
  address) once `bin/phone tcpip` has opened adb's port 5555, which lasts
  until the phone reboots. Over mobile data, keep to hot reloads: a fresh
  launch installs the whole debug APK, about 180 MiB.
- `android/`: the stock `flutter create --platforms=android` project plus
  the `gradle.properties` line that turns SDK auto-download off, and the
  launcher icon. The icon is the vector `ic_launcher_foreground.xml`;
  Android before 8 has no adaptive icons and gets the `mipmap-*dpi` PNGs,
  rendered from `android/ic_launcher_legacy.svg` at 48, 72, 96, 144 and
  192 px with `inkscape --export-type=png -w <px> -h <px>`.

## Rough edges

- **Build-time downloads outside Nix.** `maplibre_native_ffi` downloads
  the prebuilt MapLibre Native C library from GitHub releases on the first
  build.
- **One area is loaded, once.** `LOAD` shows only while the phone has no
  map, and fetches the one manifest the build names (`CHART_MANIFEST`,
  `CHART_KEY`; see `chart/README.md`).
