# chartta prototype: React Native via Expo

A minimal Expo (SDK 58, TypeScript) app for Android that draws the shared
fake map (`assets/fakemap.svg`, rendered as a React component through
`react-native-svg-transformer`) and one button that toggles a "you are here"
marker on top of it. The app is deliberately trivial; the thing under test is
the pipeline: how short the edit-to-phone loop is, and how reproducible the
toolchain is under Nix.

## What's here

| Path | Purpose |
| --- | --- |
| `flake.nix`, `flake.lock`, `.envrc` | Nix devShells. `default`: Node 22 + watchman, nothing Android. `android`: adds JDK 17 and the Android SDK for a local APK build. |
| `package.json`, `package-lock.json` | Expo SDK 58 / React Native 0.88 / `react-native-svg`. |
| `App.tsx` | The whole app. |
| `metro.config.js`, `svg.d.ts` | Make `import Map from './x.svg'` yield a component (SVGR at bundle time). |
| `app.json` | Expo app manifest (name, slug, icons). |
| `assets/` | The fake map plus the template's icon/splash PNGs, which `app.json` references. |

Generated and git-ignored: `node_modules/`, `.expo/`, `dist/` (`expo export`),
`android/` and `ios/` (`expo prebuild`), `.direnv/`.

## One-time phone setup

Install **Expo Go** from the Play Store. That is all: no developer mode, no
USB debugging, no adb. Expo Go is a prebuilt host app that downloads the
project's JavaScript bundle from the dev server on the laptop.

## The dev loop (Expo Go, no Android SDK)

```sh
cd proto/expo
direnv allow          # or: nix develop
npm install           # 1m04s measured (165 MB, 311 packages)
npx expo start        # Metro dev server on :8081; prints a QR code
```

On the phone, open Expo Go and scan the QR code (or type the
`exp://<laptop-ip>:8081` URL it prints). The first load bundles everything
(5.6 s on this machine, measured by fetching the dev bundle with curl). Then:

1. Edit `App.tsx`, e.g. change the button title.
2. Save. Metro rebundles incrementally and pushes the change to the phone
   (Fast Refresh keeps component state, so the marker stays toggled).

Measured on this machine, without a phone: after an edit, Metro served the
rebuilt bundle 85 ms after the request; the on-device refresh adds network
and Hermes load time that I could not measure here.

Useful while it runs: press `r` to force a reload, `j` to open the debugger,
`?` for the rest.

### Phone and laptop on different networks

Expo Go must reach the laptop's port 8081. On the same Wi-Fi the LAN IP
printed in the QR works. Otherwise either of:

```sh
# Tailscale: advertise the tailnet IP instead of the LAN IP
REACT_NATIVE_PACKAGER_HOSTNAME=100.68.0.118 npx expo start

# Or relay through Expo's servers (needs an Expo account; slower)
npx expo start --tunnel
```

The hostname override is verified: with it set, the manifest served at
`http://localhost:8081/` points `launchAsset.url` at `100.68.0.118:8081`.
`--tunnel` is not tried here.

Expo Go is also fine with a plain `--lan` (default) start as long as any route
exists; the firewall on the laptop must allow inbound TCP 8081.

## Checks that run without a phone

```sh
npx tsc --noEmit                       # 1.6 s
npx expo export --platform android     # bundles for Android into dist/; 9.8 s
curl http://localhost:8081/status      # "packager-status:running" once `expo start` is up
```

The export produces `dist/_expo/static/js/android/index-<hash>.hbc`
(1.7 MB of Hermes bytecode, 730 modules), which proves the SVG transformer
and the whole dependency graph bundle for Android.

## Beyond Expo Go: a standalone APK

Expo Go only hosts JavaScript. The moment the app needs a native module that
Expo Go does not bundle (a background GPS service, a map SDK with its own
native view, Bluetooth, ...) you need your own native build: a "development
build" during development and a signed APK/AAB for release. Two routes.

### Local: `expo prebuild` + Gradle, inside the Nix `android` devShell

Verified end to end on this machine (no phone, so the APK is built but not
run):

```sh
nix develop .#android                  # Node, JDK 17, Android SDK platform 37, build-tools 36.0.0 + 37.0.0, NDK 27.1.12297006, CMake 3.22.1 + 3.30.5
npx expo prebuild --platform android   # generates android/ (3 s); NB: rewrites the npm "android"/"ios" scripts to `expo run:*`
cd android && ./gradlew assembleDebug  # downloads Gradle 9.4.1 + Maven deps on first run
# -> android/app/build/outputs/apk/debug/app-debug.apk   (160 MB: 4 ABIs, unstripped; release builds are far smaller)
```

Measured: first entry into the `android` shell 52 min wall (SDK, NDK, JDK
downloads, contended with the other prototypes' downloads; the SDK is
~155 MB plus the NDK zip); Gradle first run 10 min to first failure (that is
Gradle + plugin + Maven downloads and compiling Expo's Gradle plugins; the
Gradle cache ended at 2.4 GB); the final, mostly incremental successful run
4m09s; a clean `./gradlew clean assembleDebug` afterwards 4m17s (303 s wall including
shell entry). All Gradle runs used `--no-daemon`, so a warm daemon would
shave some. The debug APK contains no JS bundle; like Expo Go it loads from
`npx expo start`, so the edit loop is the same, just hosted by your own
native shell (a "development build"). A release build (`assembleRelease`)
embeds the bundle and needs a signing key.

The SDK versions in `flake.nix` are read from
`node_modules/react-native/gradle/libs.versions.toml` and
`ReactAndroid/build.gradle.kts`; they must be bumped with every React Native
upgrade. The `aapt2FromMavenOverride` in `GRADLE_OPTS` is the usual NixOS fix
for the Maven-fetched `aapt2`, which is a dynamically linked binary that will
not run on NixOS; the build log confirms it was picked up.

What fought back, in order: the Nix SDK is read-only, and AGP's reflex when a
module asks for a component that is not installed is to download it into the
SDK. Each miss is one failed build and one more entry in
`composeAndroidPackages`: first `build-tools;36.0.0` (AGP 9.2's default for
Expo's library modules, which set none, while RN pins 37.0.0), then
`cmake;3.22.1` (AGP's default for `expo-modules-core`, which pins none, while
ReactAndroid pins 3.30.5). Three rounds total. AGP also warns that the NDK
sits at `ndk-bundle` rather than `ndk/<version>` (nixpkgs symlinks one to the
other) but builds anyway.

`app.json` sets no `android.package`, so prebuild chose
`com.anonymous.charttaexpo`; set a real one before any build that will be
installed alongside other apps or published.

Installing the APK on the phone: `adb install app-debug.apk` needs
`platform-tools` (in the `android` shell) and USB debugging on the phone plus
either the `adbusers` group / udev rules on the laptop, which are not set up.
Copying the APK over (Tailscale, `python -m http.server`, Syncthing) and
installing it from the phone's file manager avoids adb entirely.

### Cloud: EAS Build

```sh
npm install -g eas-cli   # or npx eas-cli
eas login
eas build --platform android --profile preview
```

`eas build:configure` writes `eas.json`; a `preview` profile with
`"android": {"buildType": "apk"}` yields an installable APK URL instead of
an AAB. Nothing Android-related is needed locally. Free tier has a monthly
build quota and queues; untested here (needs an Expo account).

## Rough edges

- **Expo Go is pinned to one SDK major.** The Play Store Expo Go supports
  exactly the current SDK (58 today, per expo.dev/go). When Expo ships SDK 59,
  the store app updates and this project stops loading in it until the project
  is upgraded (`npx expo install expo@latest && npx expo install --fix`), or
  the matching older Expo Go APK is side-loaded from expo.dev/go. Expect this
  roughly every four months.
- **Needing a native module ends the Expo Go story.** See "Beyond Expo Go".
  `expo-location` (foreground GPS) and `react-native-svg` are in Expo Go;
  background location, `react-native-maps` custom tiles and most
  Bluetooth libraries are not.
- **`react-native-svg-transformer` 1.5.3 vs npm hoisting.** Right after
  `create-expo-app` + `npm install`, npm had placed `@expo/metro-config` under
  `node_modules/expo/node_modules/`, so the transformer's Expo entry could not
  resolve `@expo/metro-config/babel-transformer`, its fallback
  (`metro-react-native-babel-transformer`) no longer exists in RN 0.88, and
  every bundle died with `Cannot read properties of undefined (reading
  'transformFile')`. The committed `package-lock.json` has it hoisted (a later
  `npm install`/`npm uninstall` cycle re-placed it; `npm dedupe` should do the
  same), and `expo-doctor` passes 20/20. If that error ever comes back, check
  `npm ls @expo/metro-config`. The Expo docs themselves suggest converting
  SVGs to components up front with the SVGR playground instead of a Metro
  transformer; for a map that gets edited, the transformer is the better
  trade.
- **`expo prebuild` edits `package.json`**: it rewrites `npm run android` to
  `expo run:android` (which needs adb and the SDK). Restored to
  `expo start --android` here; the Expo Go loop uses plain `npx expo start`
  anyway.
- **Nix first entry is slow.** The first `nix develop` took 7m46s wall on
  this machine, all binary-cache downloads (watchman drags in fbthrift/folly),
  and contended with two other prototypes fetching at the same time.
  Subsequent entries are instant. `nix develop` on an uncommitted flake fails
  with "not tracked by Git"; `nix develop path:.` works until the files are
  committed.
- **Unfree.** The `android` shell needs `allowUnfree` and
  `android_sdk.accept_license`; `flake.nix` sets both on a second nixpkgs
  import so the default shell stays free.
- **Node version.** Pinned to nixpkgs `nodejs_22` (22.23.4). The system has
  Node 24; Expo's CLI runs on either, but the lockfile was produced with 22.
