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
holds what the app needs of it, and nothing more:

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

Only a sheet of the finest grid has an `elevation`, and `contours` are missing
where there is no ground. The app asks for `path`, resumes and shows progress by `size`, and checks
what it got against `sha256`. `credits` say whose the data is; the app does not
read them yet.

## On this machine, and a phone on its adb

```sh
cd chart && nix develop path:.
echo 'KEYS={"me":"secret"}' > .dev.vars
(cd ../pipeline && dart run bin/credits.dart out/sheets) # in its dev shell
node publish.js ../pipeline/out/sheets --local
X_LOCAL_EXPLORER=false wrangler dev --no-bundle
```

Without that variable, wrangler also serves a page at `/cdn-cgi/explorer/`
that shows the whole bucket to anyone who reaches the port, without a key.

The [root README](../README.md) says how the app is told of it.

`cabal run fetch -- <service URL> <key> <zoom> <column> <row> <directory>` in
`app/` fetches a sheet with the app's code and no phone. `./test.sh` runs
all of it on a small sheet; its head says how.

## On Cloudflare

Served at `https://chart.chreekat.workers.dev`. Nothing here knows that
address, and the app is told it; a domain of its own is a `routes` entry in
`wrangler.jsonc`. R2 and the `workers.dev` subdomain are turned on in the
dashboard, and `wrangler r2 bucket create chart` makes the bucket, once.

No login outlasts its session:

```sh
wrangler login --scopes account:read user:read workers:write workers_scripts:write workers_tail:read
wrangler deploy
./key.sh me https://chart.chreekat.workers.dev    # only for a new key; writes chart.json for the app
node publish.js ../pipeline/out/sheets --remote
./check.sh                                        # keys, resuming and the cache
wrangler logout
```

Then the dashboard, at Profile > Access Management > Connected Applications,
should no longer list Wrangler: `wrangler logout` says it worked even when
Cloudflare refused.

Wrangler uploads files of up to 315 MB. `wrangler dev` has no cache like
Cloudflare's, so only `check.sh` tells whether that works.
