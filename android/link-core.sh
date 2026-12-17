#!/usr/bin/env bash
# Builds the core for the phone and puts it where Gradle packs it from.
set -euo pipefail
cd "$(dirname "$0")"
core=$(nix build path:..#core-android --no-link --print-out-paths)
libs=app/src/main/jniLibs/arm64-v8a
rm -rf "$libs"
mkdir -p "$libs"
cp "$core"/lib/*.so "$libs"/
chmod u+w "$libs"/*.so
