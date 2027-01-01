#!/usr/bin/env bash
# Publishes a small sheet to a Worker on this machine and fetches it with curl
# and with the app's own code. Needs app/'s dev shell for `cabal`, besides
# this one's: `nix develop ../app -c nix develop path:. -c ./test.sh`.
set -euo pipefail
cd "$(dirname "$0")"

port=${PORT:-8799}
manifest=http://localhost:$port/v1/sheets/6/36/15.json
map=$PWD/test/osm.pmtiles
elevation=$PWD/../app/test/taivaskero.pmtiles
contours=$PWD/test/contours.pmtiles
tmp=$(mktemp -d)
trap 'kill "${server:-}" 2>/dev/null || true; wait; rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $1" >&2
  [ ! -e "$tmp/log" ] || cat "$tmp/log" >&2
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
publish() { node publish.js "$tmp/sheets" --local --persist-to "$tmp/state"; }
publish 2>/dev/null && fail 'an archive is not published without its credits'
credits='[{"owner":"Us","license":"Free","url":"us.example"}]'
echo "{\"map\":$credits,\"contours\":$credits,\"elevation\":$credits}" >"$tmp/sheets/6/36/15/credits.json"
publish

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
[ "$(status "$object")" = 401 ] || fail 'an archive needs a key too'
curl -s "${key[@]}" -H 'Range: bytes=1000-' "$object" | cmp - <(tail -c +1001 "$map") || fail 'a range is served'

# The app, its map already begun.
resumed() { grep -c '"status":206' "$tmp/log" || true; }
before=$(resumed)
mkdir "$tmp/app"
head -c 5000 "$map" >"$tmp/app/${object##*/}.part"
(cd ../app && cabal run --offline -v0 fetch -- "http://localhost:$port" secret 6 36 15 "$tmp/app")
cmp "$tmp/app/map.pmtiles" "$map" || fail 'the app has the map'
cmp "$tmp/app/contours.pmtiles" "$contours" || fail 'the app has the contours'
cmp "$tmp/app/elevation.pmtiles" "$elevation" || fail 'the app has the elevation'
[ "$(ls "$tmp/app" | wc -l)" = 3 ] || fail 'the app leaves no parts behind'
[ "$(resumed)" -gt "$before" ] || fail 'the app resumes'
echo PASS
