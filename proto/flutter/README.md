# chartta: Flutter prototype

A minimal Flutter app for Android: the fake topo sheet from
`../assets/fakemap.svg`, rendered with `flutter_svg`, and one button that
toggles a "you are here" pin on top of it. The point is the pipeline, not the
app: how short the edit-to-phone loop is, and how reproducible the toolchain
is under Nix.

## What's here

- `flake.nix` / `flake.lock`: a devShell with Flutter (nixpkgs' `flutter`,
  Android artifacts only), the Android SDK via
  `androidenv.composeAndroidPackages` (platform 36, build-tools 36.0.0,
  NDK 28.2, platform-tools for `adb`, cmdline-tools), JDK 17, and the environment
  variables Gradle and Flutter need. Nothing is installed system-wide.
- `.envrc`: `use flake`.
- `lib/main.dart`: the whole app. `test/map_page_test.dart` pins the toggle.
- `assets/fakemap.svg`: a copy of the shared fake map.
- `android/`: the stock `flutter create` Android host project, plus one
  line in `gradle.properties` (see Rough edges). `ios/`, `macos/`, `linux/`, `windows/`, `web/` were never generated
  (`flutter create --platforms=android`).

## One-time phone setup

1. Enable Developer options: Settings > About phone, tap "Build number"
   seven times.
2. Then pick one of:

   **Wireless debugging (Android 11+, no udev rules needed).** Phone and
   laptop on the same network (LAN, or Tailscale). On the phone: Settings >
   System > Developer options > Wireless debugging > on, then "Pair device
   with pairing code". It shows an `ip:port` and a six-digit code. In the
   devShell:

   ```sh
   adb pair <phone-ip>:<pairing-port>   # type the six-digit code
   adb connect <phone-ip>:<debug-port>  # the port shown on the main Wireless debugging screen
   adb devices
   ```

   The connect port survives until wireless debugging is toggled off; the
   pairing is remembered, so only `adb connect` is needed next time.

   **USB debugging.** Developer options > USB debugging > on. On NixOS, adb
   over USB needs udev rules and group membership that this machine does not
   currently have (expect `no permissions` in `adb devices`). In your NixOS
   config:

   ```nix
   programs.adb.enable = true;              # udev rules + the adbusers group
   users.users.b.extraGroups = [ "adbusers" ];
   ```

   Rebuild, log out and back in (new group), plug the phone in, accept the
   "Allow USB debugging?" prompt on the phone. `programs.adb.enable` also
   installs a system-wide `adb`; the devShell's own `adb` shadows it on
   `PATH`, and they coexist fine since both talk to one adb server.

## Dev loop

```sh
cd proto/flutter
direnv allow            # first time only; builds/downloads the toolchain
flutter doctor          # Android toolchain + a connected device should be green
flutter devices         # the phone must show up here
flutter run             # builds a debug APK, installs it, attaches hot reload
```

The first `flutter run` (or `flutter build`) also fills `~/.gradle` with
Gradle, the Android Gradle plugin and Kotlin; budget a quarter of an hour
(timings below).

With `flutter run` attached, edit `lib/main.dart` and press:

- `r`: hot reload (keeps app state),
- `R`: hot restart (resets state),
- `q`: quit.

`flutter run` picks the only connected device automatically; with several,
`flutter run -d <id>` using an id from `flutter devices`.

Without a phone: `flutter test` runs the widget test, `flutter analyze` lints.

## Installable APK

```sh
flutter build apk --debug            # build/app/outputs/flutter-apk/app-debug.apk
flutter build apk                    # release; build/app/outputs/flutter-apk/app-release.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The release APK is signed with the debug key (the template default), which is
fine for sideloading. Alternatively copy the APK to the phone by any means
and open it; Android asks to allow installs from that app once.

## Rough edges

All numbers below were measured on this machine on 2026-11-05, on the
commit this README is part of, with no phone attached.

- **Nothing here has been run on a phone yet.** `flutter run`, hot reload,
  `adb install` and wireless pairing are documented from Flutter's and
  Android's docs, not from a run; what was verified locally is
  `flutter analyze`, `flutter test`, `flutter build apk --debug` and
  `flutter build apk` (release) succeeding.
- **Cold toolchain: ~75 min, 6.35 GiB.** The first `nix develop` took 66 min
  wall (20 s CPU): Flutter's engine artifacts and the Android SDK zips are
  fixed-output derivations fetched from Google, not from cache.nixos.org.
  Adding the NDK afterwards took another 8.5 min. Closure of the devShell's
  toolchain: 6.35 GiB (flutter 2.0 GiB, Android SDK 4.4 GiB of which the NDK
  is ~2.8 GiB, JDK 17 0.78 GiB). Without the NDK it was 3.50 GiB.
- **Why the NDK is in the flake.** The `flutter create` template sets
  `ndkVersion = flutter.ndkVersion` and the Android Gradle plugin resolves
  that at configuration time: with no NDK in the SDK it ran `sdkmanager` to
  install one into the Nix store, which failed after 11 min 41 s of
  downloading. The flake now ships exactly the NDK version Flutter's Gradle
  plugin defaults to, and `android/gradle.properties` turns AGP's SDK
  auto-download off so a future mismatch fails in seconds with a clear
  message. The cheaper alternative, deleting the `ndkVersion` line and
  dropping `includeNDK`, saves 2.8 GiB; I expect AGP would then package
  `libflutter.so`/`libapp.so` unstripped in release builds (the warning
  Flutter's template exists to avoid), but I did not try it.
- **Version coupling to watch when bumping `flake.lock`.** `platformVersion`,
  `buildToolsVersion` and `ndkVersion` in `flake.nix` must track the Flutter
  SDK's defaults. Check with
  `grep -n 'Version' $FLUTTER_ROOT/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`
  inside the devShell (as of Flutter 3.47.4: compileSdk 36, targetSdk 36,
  minSdk 24, NDK 28.2.13676358). Note nixos-unstable's `flutter` is 3.47.4;
  `flutter341`, `flutter344` etc. exist if an older release is wanted.
- **Gradle lives outside Nix.** `android/gradle/wrapper/gradle-wrapper.properties`
  pins Gradle 9.3.1 and `android/settings.gradle.kts` pins AGP 9.1.0 /
  Kotlin 2.4.0, but they are downloaded by the wrapper into `~/.gradle`
  (2.1 GB after one debug + one release build), as are all Maven
  dependencies. Reproducible by version pin, not by hash.
- **Build times** (`flutter build apk`, this machine, fresh `~/.gradle`):
  cold debug 13 min 47 s (almost all of it downloads; 19 s user CPU);
  debug after a one-line edit to `lib/main.dart` 26.7 s; first release build
  5 min 23 s. Debug APK 168 MB (all ABIs, debug engine), release APK 45 MB
  (fat; `flutter build apk --split-per-abi` makes per-ABI ones, not measured).
- **`flutter doctor` noise.** It reports "Some Android licenses not
  accepted" even though the license files are in the SDK and builds succeed;
  I did not chase it (my guess is that the check wants to write to the SDK).
  It also flags the missing Linux desktop toolchain and Chrome: intentional,
  the flake builds Flutter with Android artifacts only.
- **`aapt2` override.** `GRADLE_OPTS` points Gradle at the Nix-patched
  `aapt2` from build-tools, the standard NixOS fix for the Maven one being
  dynamically linked against `/lib64/ld-linux-x86-64.so.2`. It was set from
  the start, so I did not observe the failure it prevents.
- **Untracked flake.** Inside a git repo Nix only sees tracked files, so
  `nix develop` / `direnv allow` fail with "not tracked by Git" until the
  files are added; `nix develop path:.` works regardless.
- **Telemetry.** The Flutter CLI reports usage to Google from the second run
  on; `flutter --disable-analytics` opts out.
