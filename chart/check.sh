#!/usr/bin/env bash
# Checks the deployed service, as chart.json names it, on the overview's
# archives: keys, resuming, and the cache by what `wrangler tail` shows. Run
# it while logged in. An archive cached since before shows no MISS.
set -euo pipefail
cd "$(dirname "$0")"

tmp=$(mktemp -d)
trap 'kill "${tail:-}" 2>/dev/null || true; rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}
chart() { node -p 'JSON.parse(require("node:fs").readFileSync("chart.json"))[process.argv[1]]' "$1"; }
url=$(chart url)
# Keeps the key out of the arguments, which any process can read.
get() { curl -q -sS -H @<(echo "Authorization: Bearer $(chart key)") "$@"; }

wrangler tail --format pretty >"$tmp/tail" 2>&1 &
tail=$!
manifest=$url/v1/sheets/0/0/0.json
# Asks until the tail shows it is listening.
deadline=$((SECONDS + 60))
until get -o "$tmp/manifest" -w '%{http_code}' "$manifest" | grep -q 200 && grep -q '"who"' "$tmp/tail"; do
  [ $SECONDS -lt $deadline ] || { cat "$tmp/tail" >&2; fail 'no manifest, or nothing in the tail'; }
  sleep 1
done
[ "$(curl -q -s -o /dev/null -w '%{http_code}' "$manifest")" = 401 ] || fail 'no key is refused'

for kind in map contours; do
  path=$(node -p 'JSON.parse(require("node:fs").readFileSync(process.argv[1]))[process.argv[2]].path' "$tmp/manifest" "$kind")
  whole=$tmp/$kind
  # The contours' first request is for a range, which the cache has yet to see whole.
  if [ "$kind" = contours ]; then
    [ "$(get -r 1000-1999 -o "$tmp/range" -w '%{http_code}' "$url$path")" = 206 ] || fail 'a range is served uncached'
  fi
  for _ in 1 2; do get -o "$whole" -w "$kind: %{http_code}, %{size_download} bytes in %{time_total} s\n" "$url$path"; done
  [ "$(sha256sum "$whole" | cut -d' ' -f1)" = "${path##*/}" ] || fail "the $kind arrives whole"
  head -c 5000 "$whole" >"$tmp/part"
  [ "$(get -C - -o "$tmp/part" -w '%{http_code}' "$url$path")" = 206 ] || fail 'a cut download resumes'
  cmp "$tmp/part" "$whole" || fail 'a resumed download is the same'
done
cmp "$tmp/range" <(tail -c +1001 "$tmp/contours" | head -c 1000) || fail 'a range is the right one'

until grep -q '"/v1/o/.*"cache":"HIT"' "$tmp/tail"; do
  [ $SECONDS -lt $((deadline + 60)) ] || { cat "$tmp/tail" >&2; fail 'nothing comes from the cache'; }
  sleep 1
done
grep -o '{"who".*}' "$tmp/tail"
echo PASS
