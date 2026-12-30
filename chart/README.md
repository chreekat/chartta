# chart

[chart.chartta.fi](../plans/chart-chartta-fi.md): serves the app the
archives `pipeline/` builds. `worker.js` is the service, a Cloudflare
Worker in front of an R2 bucket; `publish.js` fills the bucket.

    GET /v1/<region>/manifest.json    which archives a region has
    GET /v1/o/<sha256>                an archive; takes a Range

A request shows a key, as `Authorization: Bearer <key>`. The manifest
holds what the app uses of it, and nothing more:

```json
{
  "map":       { "path": "/v1/o/0f22…", "sha256": "0f22…", "size": 145507 },
  "elevation": { "path": "/v1/o/5e4f…", "sha256": "5e4f…", "size": 79939 }
}
```

The app asks for `path`, resumes and shows progress by `size`, and checks
what it got against `sha256`.

## On this machine, and a phone on its adb

```sh
cd chart && nix develop path:.
echo 'KEYS={"me":"secret"}' > .dev.vars
node publish.js pallas ../pipeline/out/pallas.pmtiles ../pipeline/out/pallas-elevation.pmtiles --local
wrangler dev
```

Then, from `app/`'s dev shell, with the phone's own `map.pmtiles` moved
away:

```sh
adb reverse tcp:8787 tcp:8787
./run-hot.sh --dart-define=CHART_MANIFEST=http://localhost:8787/v1/pallas/manifest.json --dart-define=CHART_KEY=secret
```

`dart run tool/fetch.dart <manifest URL> <key> <directory>` in `app/`
fetches with the app's code and no phone. `./test.sh` runs all of it on
two small archives; its head says how.

## On Cloudflare

Once, with `chartta.fi` a zone of the account: `wrangler login`,
`wrangler r2 bucket create chart`, `wrangler deploy`, and `wrangler secret
put KEYS` for the keys, as JSON by holder's name. Publishing is the same
command with `--remote` for `--local`. Wrangler uploads files of up to
315 MB.
