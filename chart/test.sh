#!/usr/bin/env bash
# Publishes a small sheet to a Worker on this machine and fetches them
# with curl and with either app's own code. Needs app/'s dev shell for `dart`
# and haskell/'s for `cabal`, besides this one's: `nix develop path:../app -c
# nix develop ../haskell -c nix develop path:. -c ./test.sh`.
# APPS=haskell leaves the first of them out.
set -euo pipefail
cd "$(dirname "$0")"

port=${PORT:-8799}
manifest=http://localhost:$port/v1/sheets/6/36/15.json
map=$PWD/../app/test/map/osm.pmtiles
elevation=$PWD/../app/test/elevation/taivaskero.pmtiles
contours=$PWD/../app/test/map/contours.pmtiles
tmp=$(mktemp -d)
trap 'kill "${server:-}" 2>/dev/null || true; wait; rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $1" >&2
  cat "$tmp/log" >&2
  exit 1
}

# Tries a command until it succeeds, for up to a minute while the server runs.
await() {
  local deadline=$((SECONDS + 60))
  until "$@"; do
    kill -0 "$server" 2>/dev/null || fail 'the server stopped'
    [ $SECONDS -lt $deadline ] || fail "still not so after a minute: $*"
    sleep 0.2
  done
}

mkdir -p "$tmp/sheets/6/36/15"
cp "$map" "$tmp/sheets/6/36/15/map.pmtiles"
cp "$contours" "$tmp/sheets/6/36/15/contours.pmtiles"
cp "$elevation" "$tmp/sheets/6/36/15/elevation.pmtiles"
node publish.js "$tmp/sheets" --local --persist-to "$tmp/state"

wrangler dev --port "$port" --persist-to "$tmp/state" --var 'KEYS:{"tester":"secret"}' \
  >"$tmp/log" 2>&1 &
server=$!

status() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
key=(-H 'Authorization: Bearer secret')
ready() { [ "$(status "${key[@]}" "$manifest")" = 200 ]; }
await ready

[ "$(status "$manifest")" = 401 ] || fail 'no key is refused'
[ "$(status -H 'Authorization: Bearer other' "$manifest")" = 401 ] || fail 'an unknown key is refused'
[ "$(status "${key[@]}" "${manifest/15/16}")" = 404 ] || fail 'a sheet not published is not found'

object=http://localhost:$port/v1/o/$(sha256sum "$map" | cut -d' ' -f1)
curl -s "${key[@]}" "$object" | cmp - "$map" || fail 'an archive is served as published'
hit() { curl -s -D - -o /dev/null "${key[@]}" "$object" | grep -qi '^cf-cache-status: hit'; }
await hit
[ "$(status "$object")" = 401 ] || fail 'a cached archive needs a key too'
# Once cached and once not: the elevation has not been fetched yet.
for archive in "$map" "$elevation"; do
  curl -s "${key[@]}" -H 'Range: bytes=1000-' "${object%/*}/$(sha256sum "$archive" | cut -d' ' -f1)" |
    cmp - <(tail -c +1001 "$archive") || fail 'a range is served'
done

# Either app, its map already begun.
flutter() { (cd ../app && dart run tool/fetch.dart "$manifest" secret "$1"); }
haskell() { (cd ../haskell && cabal run --offline -v0 fetch -- "http://localhost:$port" secret 6 36 15 "$1"); }
for app in ${APPS:-flutter haskell}; do
  resumed() { grep -c '"status":206' "$tmp/log" || true; }
  before=$(resumed)
  mkdir "$tmp/$app"
  head -c 5000 "$map" >"$tmp/$app/${object##*/}.part"
  "$app" "$tmp/$app"
  cmp "$tmp/$app/map.pmtiles" "$map" || fail "the $app app has the map"
  cmp "$tmp/$app/contours.pmtiles" "$contours" || fail "the $app app has the contours"
  cmp "$tmp/$app/elevation.pmtiles" "$elevation" || fail "the $app app has the elevation"
  [ "$(ls "$tmp/$app" | wc -l)" = 3 ] || fail "the $app app leaves no parts behind"
  [ "$(resumed)" -gt "$before" ] || fail "the $app app resumes"
done
echo PASS
