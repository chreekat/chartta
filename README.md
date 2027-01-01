# chartta

A trip planning app for multi-day hiking. First target: a class of wilderness
guide trainees. Nothing of that exists yet.

[VISION.md](VISION.md) says what chartta is for, [DESIGN.md](DESIGN.md)
the principles it looks and handles by, [ARCHITECTURE.md](ARCHITECTURE.md) how it is
built.
[PLAN.md](PLAN.md) is the plan by which it was built anew in Haskell, in place
of a Flutter app.

## Status

`haskell/` is the app. It shows an OpenStreetMap overview of the world, and
over it, where `pipeline/` has built one, a detailed map that it fetches as the
map is zoomed in: today MML's raster `maastokartta` of one test area. The code
and its tests describe what the app does.
The app never talks to MML and no build carries the API key; the key is
used only by the pipeline, on the laptop.

## Running it

You need an x86_64 Linux laptop with Nix (flakes enabled) and an Android
phone, 11 or newer. Each of `haskell/`, `pipeline/` and `chart/` is a Nix
flake, whose dev shell brings everything else. The app is built with
[katdroid](https://github.com/chreekat/katdroid), whose cache `haskell/`
names: accept it (`--accept-flake-config`), or GHC is built anew.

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
deployed yet.

Tests of the pipeline: `dart test` there.

The app is built in `haskell/`. Under development it goes by "chartta hs", an
app of its own beside the one in use:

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

Without `chart.json` it fetches nothing, and draws the sheets it has, or
those that adb puts beside the file:

```sh
adb push out/sheets /sdcard/Android/data/net.chreekat.chartta.haskell/files/maps/1
```

The app in use, `net.chreekat.chartta`, goes on with its data if the update is
signed with the key that the installed one is signed with. So far that is the
debug key of the machine that first built it, whose password everyone knows:

```sh
nix run .#update-sign -- --ks ~/.android/debug.keystore --ks-pass pass:android --out chartta.apk
nix run .#check-store -- chartta.sqlite    # whether the app understands all of a copy of the data
```

Uninstalling it deletes its points, routes and maps.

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
Over mobile data, keep to ghcid: each install sends the whole APK again.

The laptop's firewall must let in mDNS replies, UDP port 5353 (on
NixOS: `networking.firewall.allowedUDPPorts = [ 5353 ];`). Don't install
adb system-wide: one of another version restarts the dev shell's adb
server.

On the phone, turn on Developer options (Settings, About phone, tap Build
number seven times), then Settings, System, Developer options, Wireless
debugging. Pair once: "Pair device with pairing code" on
the phone, then `bin/phone pair <code>` from `haskell/`'s dev shell. After that adb
connects by itself whenever wireless debugging is on; the phone turns it
off while it sleeps, and the port changes each time, so `adb mdns
services` then `adb connect <ip:port>` brings it back.

## License

© 2026 Bryan Richter. chartta is free software under the
[GNU Affero General Public License, version 3](LICENSE). The maps,
elevations and lettering it shows have licenses of their own, listed in
the app under UTIL.
