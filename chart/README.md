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
  "map":       { "path": "/v1/o/0f22…", "sha256": "0f22…", "size": 145507 },
  "contours":  { "path": "/v1/o/8a11…", "sha256": "8a11…", "size": 6038294 },
  "elevation": { "path": "/v1/o/5e4f…", "sha256": "5e4f…", "size": 79939 }
}
```

Only a sheet of the finest grid has an `elevation`, and `contours` are missing
where there is no ground. The app asks for `path`, resumes and shows progress by `size`, and checks
what it got against `sha256`.

## On this machine, and a phone on its adb

```sh
cd chart && nix develop path:.
echo 'KEYS={"me":"secret"}' > .dev.vars
node publish.js ../pipeline/out/sheets --local
X_LOCAL_EXPLORER=false wrangler dev --no-bundle
```

Without that variable, wrangler also serves a page at `/cdn-cgi/explorer/`
that shows the whole bucket to anyone who reaches the port, without a key.

Then, from `app/`'s dev shell:

```sh
adb reverse tcp:8787 tcp:8787
flutter run --dart-define=CHART=http://localhost:8787 --dart-define=CHART_KEY=secret
```

`dart run tool/fetch.dart <manifest URL> <key> <directory>` in `app/`
fetches a sheet with the app's code and no phone. `./test.sh` runs all of
it on a small sheet; its head says how.

## On Cloudflare

Once, with `chartta.fi` a zone of the account: `wrangler login`,
`wrangler r2 bucket create chart`, `wrangler deploy`, and `wrangler secret
put KEYS` for the keys, as JSON by holder's name. Publishing is the same
command with `--remote` for `--local`. Wrangler uploads files of up to
315 MB.
