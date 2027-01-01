# chart

[chart.chartta.fi](../plans/chart-chartta-fi.md): serves the app the
sheets `pipeline/` cuts. `worker.js` is the service, a Cloudflare
Worker in front of an R2 bucket; `publish.js` fills the bucket.

    GET /v1/sheets/<zoom>/<column>/<row>.json    a sheet's manifest
    GET /v1/o/<sha256>                           an archive; takes a Range

A sheet is a tile of the grid at zoom 0, 6 or 9, and what lies below it
down to the next grid; `0/0/0` is the overview of the world. 404 means
there is none.

A request shows a key, as `Authorization: Bearer <key>`. The manifest
holds what the app uses of it, and nothing more:

```json
{
  "map": {
    "path": "/v1/o/0f22…", "sha256": "0f22…", "size": 145507,
    "credits": [
      {
        "owner": "© OpenStreetMap contributors. Tiles by Protomaps.",
        "license": "Open Database License (ODbL) 1.0",
        "url": "openstreetmap.org/copyright"
      }
    ]
  },
  "contours":  { "path": "/v1/o/8a11…", "sha256": "8a11…", "size": 6038294, "credits": […] },
  "elevation": { "path": "/v1/o/5e4f…", "sha256": "5e4f…", "size": 79939, "credits": […] }
}
```

Only a sheet of the finest grid has `contours` or an `elevation`, and maybe
neither. The app asks for `path`, resumes and shows progress by `size`, and checks
what it got against `sha256`. It keeps `credits` beside the archive, for its
LICENSE page.

The app asks for the manifest of a sheet on its display once a day, and when it
starts. A `sha256` other than that of the archive it holds is a newer one, which
it fetches over an unmetered network and draws once it is whole.

## On this machine, and a phone on its adb

```sh
cd chart && nix develop path:.
echo 'KEYS={"me":"secret"}' > .dev.vars
(cd ../pipeline && dart run bin/credits.dart out/sheets) # in its dev shell
node publish.js ../pipeline/out/sheets --local
wrangler dev --no-bundle
```

Then, from `app/`'s dev shell:

```sh
adb reverse tcp:8787 tcp:8787
flutter run --dart-define=CHART=http://localhost:8787 --dart-define=CHART_KEY=secret
```

`dart run tool/fetch.dart <service URL> <key> <directory> <zoom>/<column>/<row>`
in `app/` fetches a sheet, or what is newer of it, with the app's code and no
phone. `./test.sh` runs all of
it on a small sheet; its head says how.

## On Cloudflare

Served at `https://chart.<subdomain>.workers.dev`, the subdomain being the
account's. Once, with R2 turned on in the account's dashboard:

```sh
wrangler login
wrangler r2 bucket create chart
wrangler deploy             # asks for a subdomain if the account has none
wrangler secret put KEYS    # as JSON by holder's name: {"me":"<openssl rand -hex 32>"}
```

Publishing is the same command with `--remote` for `--local`. Wrangler
uploads files of up to 315 MB.

`wrangler tail` shows each request, with what the cache made of it: fetching
an archive twice reads `MISS`, then `HIT`. `wrangler dev` has no such cache.

Nothing here knows its own address, and the app is told it. Another one is a
`routes` entry in `wrangler.jsonc` and a `wrangler deploy`.
