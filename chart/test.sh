#!/usr/bin/env bash
# Publishes a small sheet to a Worker on this machine and fetches them
# with curl and with the app's own code. Needs app/'s dev shell for `dart`,
# besides this one's: `nix develop path:../app -c nix develop path:. -c ./test.sh`.
set -euo pipefail
cd "$(dirname "$0")"

port=${PORT:-8799}
manifest=http://localhost:$port/v1/sheets/9/290/122.json
map=$PWD/../app/test/map/osm.pmtiles
elevation=$PWD/../app/test/elevation/taivaskero.pmtiles
contours=$PWD/../app/test/map/contours.pmtiles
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

mkdir -p "$tmp/sheets/9/290/122"
cp "$map" "$tmp/sheets/9/290/122/map.pmtiles"
cp "$contours" "$tmp/sheets/9/290/122/contours.pmtiles"
cp "$elevation" "$tmp/sheets/9/290/122/elevation.pmtiles"
publish() { node publish.js "$tmp/sheets" --local --persist-to "$tmp/state"; }
publish 2>/dev/null && fail 'an archive is not published without its credits'
credits='[{"owner":"Us","license":"Free","url":"us.example"}]'
echo "{\"map\":$credits,\"contours\":$credits,\"elevation\":$credits}" >"$tmp/sheets/9/290/122/credits.json"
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
[ "$(status "${key[@]}" "${manifest/122/123}")" = 404 ] || fail 'a sheet not published is not found'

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

# The app, its map already begun.
phone=$tmp/phone/9/290/122
app() { (cd ../app && dart run tool/fetch.dart "http://localhost:$port" secret "$tmp/phone" 9/290/122); }
holds() { # <kind> <file>
  local kept
  kept=$phone/$1-$(sha256sum "$2" | cut -d' ' -f1)
  cmp "$kept.pmtiles" "$2" && cmp "$kept.json" <(printf %s "$credits")
}
mkdir -p "$phone"
head -c 5000 "$map" >"$phone/${object##*/}.part"
app
for kind in map contours elevation; do
  holds "$kind" "${!kind}" || fail "the app has the $kind and its credits"
done
[ "$(ls "$phone" | wc -l)" = 6 ] || fail 'the app leaves no parts behind'
grep -q '"status":206' "$tmp/log" || fail 'the app resumes'

# A newer map, once the edge lets go of the old manifest.
newer=$contours
cp "$newer" "$tmp/sheets/9/290/122/map.pmtiles"
publish
fetched=$(grep -c '"path":"/v1/o/' "$tmp/log")
newest() { curl -s "${key[@]}" "$manifest" | grep -q "\"map\":{\"path\":\"/v1/o/$(sha256sum "$newer" | cut -d' ' -f1)"; }
await newest
app
holds map "$newer" || fail 'the app has the newer map'
[ "$(grep -c '"path":"/v1/o/' "$tmp/log")" = $((fetched + 1)) ] || fail 'the app fetches only what is new'
app
[ "$(ls "$phone" | wc -l)" = 6 ] || fail 'the old map goes when the app next starts'
echo PASS
