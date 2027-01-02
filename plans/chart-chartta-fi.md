# Plan: chart.chartta.fi, delivering map data

## Context

The app draws its map only from archives on the phone. The detailed ones
come from a service that runs on the author's laptop, so only the author
has a detailed map.

A phone cannot hold a detailed map of a whole country: Finland's is
about 60 GB **(estimate, from [map-data.md](map-data.md))**. So a phone
holds the squares of ground its user looked at or its routes cross, and it
fetches them over the network before a trip. Nothing on the network serves
them.

The data is big and mostly unchanging: a square a phone fetched a year
ago is usually still right. Not all of it is ours to give to everyone:
the open sources ask for attribution, and a nonfree map for Britain is
still on the table. And bandwidth anyone can pull is a bill anyone can
run up.

## Goals

- An archive is fetched with one request, answered from a CDN edge
  almost always.
- Who may fetch what is decided at the edge, without a round trip to
  anything of ours.
- Publishing a release uploads only what no earlier release had, and an
  archive that did not change keeps its URL.
- A newer archive costs a client that has an older one only about what
  changed between them.
- Any client ever written can read what the service serves today.
- Every archive is served with its licenses and attribution.
- Serving costs about the same for a thousand people as for ten.

## Non-goals

- Where releases come from: chart-sourcing.md.
- What a client fetches, keeps or removes.
- A tile server. The service serves whole archives, never a tile at a
  time.
- User accounts, sign-up, payment, and permission finer than "may
  fetch". The first users are the author and a few technically savvy
  friends; permission is a hole in the design that a simple check fills
  for now.

## Design

chart.chartta.fi is a data source of its own, with chartta its first
client. It takes releases of archives from a separate project,
[chart-sourcing.md](chart-sourcing.md), and serves them to whoever may
have them.

    release ──publish──▶ R2 ◀── Worker ◀── client

**The API is found by experiment, from the app backwards.** What the app
needs decides the API between chart.chartta.fi and its clients; the API
decides what publish needs; and that decides what a release holds. Each
is found in that order, by trying it against the one before, and fixed
only once it works. This plan fixes only what follows from caching,
permission and compatibility.

**A release is a directory of sheets**, `<zoom>/<column>/<row>/`, each
with a `map.pmtiles`, maybe a `contours.pmtiles` and an
`elevation.pmtiles`, and a `credits.json` saying whose the data of each
is. Another kind of data is another file. Delivery asks that every
archive be at most 512 MB, the reason below.

**A release's archives are unpacked**: PMTiles with nothing compressed
inside, neither tiles nor directories, each distinct tile once, in the
order of tile ids. Gzip spreads a small edit over the whole tile, so a
diff of archives of gzipped tiles is mostly whole tiles. It is the
unpacked archive that a client keeps and reads, and its SHA-256 is its
identity. That costs the client about 1.5 times the space.

**What travels is zstd**: an archive whole, or as a diff, which is the
same archive compressed with an older one as its dictionary (`zstd
--patch-from`). Applying a diff is decompressing it with the old archive
at hand. Sizes in MB, of the overview and three sheets of southwest
England at zoom 9, to the build of 2027-01-02 **(verified: each diff
rebuilt its archive byte for byte)**:

| what | MB |
|---|---|
| gzipped archives | 105.5 |
| unpacked archives, as kept | 156.7 |
| whole, as zstd | 88.1 |
| diff from 6 days before | 0.42 |
| diff from 5 months before | 5.3 |

**Publish decides which diffs there are.** It makes one from each
earlier release it is given, for each archive that differs, and the
manifest names a diff only if it is smaller than the whole. A client
whose archive the manifest names no diff from takes the whole.

**Objects are immutable and content-addressed.** Whatever travels is
stored under the SHA-256 of its bytes. Nothing at such a path ever
changes, so it is cached forever at every layer (`Cache-Control: public,
max-age=31536000, immutable`), a client can check what it got against
the name it asked for, and an interrupted download resumes with a range
request. What a client rebuilt from a diff it checks against the
archive's own hash, and takes the whole if they differ.

**One small mutable thing per sheet: its manifest.** A JSON document
saying which archives it has: at least each one's object path, hash and
size, and beyond that what the app turns out to need. It is the only
path whose content
changes, so it alone has a short cache life: a
minute. Its fields are only ever added, and readers
are expected to ignore what they do not know, so a manifest written
today is readable by any client written before it. Breaking that would
need a new path prefix and serving both.

**URL layout.**

    /v1/sheets/<zoom>/<column>/<row>.json    mutable, short TTL
    /v1/o/<sha256>                           immutable, forever

An archive's member of the manifest gains `unpacked`, beside the
`path`, `sha256` and `size` of a gzipped archive that older clients read:

    "unpacked": {
      "sha256": "<of the unpacked archive>", "size": 75209898,
      "whole": { "path": "/v1/o/…", "size": 40758691 },
      "from": {
        "<sha256 of an older unpacked archive>": { "path": "/v1/o/…", "size": 132496 }
      }
    }

A sheet nobody made has no manifest: the 404 tells a client there is
nothing to fetch there, with no list of what exists to keep.

The manifest names each object by its path, so the object layout can
change, say to put a license class in it, without an old client
noticing.

**Publish uploads only new objects, then the manifest.** Objects first,
manifest last, so no manifest names an object that is not there. An
archive whose hash the sheet's manifest already names is unchanged, and
is neither compressed nor uploaded again: another version of zstd may
pack the same archive into other bytes.
Nothing is ever deleted, so every object any manifest ever named stays
fetchable, however old the manifest a client holds. Publish is a
one-shot program that runs where the release was built.

**It lives in this repository**, in `chart/` beside the app and
`pipeline/`: the Worker and publish.

**Permission is one check at the edge, a hole to fill later.** Every
request passes through a single function at the edge, "may this request
have this path?", and then is served from cache. The credential is never
part of the cache key, so everyone shares one cached copy; nothing of
ours is called per request, and the origin bucket is readable only by
the edge.

To start, the function looks the request's bearer key up in a short list
kept in the edge's configuration: one random key per person, handed over
by hand, revoked by deleting it. When there are more people, or a source
whose license limits who may have it, the same function checks a
signed, expiring token naming what its holder may fetch instead, and
nothing else in the design changes.

**Serving on Cloudflare: R2 behind a Worker.** It is the one provider at
hand with both a global edge and free egress from its own storage. AWS
and Google charge for every byte out; Hetzner and Vultr have no edge.
Cloudflare's terms say that below Enterprise, video and other large
files go through the CDN only by way of its paid services, the
Developer Platform (Workers and R2) named first; otherwise it may limit
or disable the CDN. The Developer Platform "can be used to host
content", subject to temporary limits if requests put an undue burden
on its network **(verified: the Service-Specific Terms, updated
2026-12-14)**. So the Worker runs on the paid plan, which makes this
arrangement unambiguously the one the terms ask for; until others than
the author use it, the free plan will do. R2 speaks the S3
API and the Worker is one function in JavaScript, so leaving costs a
rewrite of that function and a bulk copy.

**Every object is at most 512 MB**, the largest file Cloudflare caches
below its Enterprise plan; the cache in front of a Worker has the same
limit, and a Worker's response has none **(verified)**.

**The address is a `workers.dev` one while prototyping**, and a domain's
later, which takes that domain's whole DNS on Cloudflare. The cache is the
one Cloudflare puts in front of a Worker's entrypoint, which works at
either address **(verified: Cloudflare's announcement)**; the Cache API is
only said to work on a domain of one's own.

## Alternatives considered

- **Serving tiles, not archives** (a tile server or PMTiles over HTTP).
  A client wanting an archive would make thousands of requests for it,
  and the edge's hit rate would become every request's latency.
- **Diffs of the gzipped archives.** Clients keep less, and the diffs are
  16 MB instead of 0.42 after 6 days, and 69 instead of 5.4 after 5 months
  **(verified, on those sheets and two at zoom 6)**.
- **Fetching only the changed tiles**, by ranges of the new archive. It
  needs no diffs made ahead and works from any old version, but takes many
  requests, and the changed tiles are 23 MB after 6 days **(verified, on
  the same sheets)**.
- **Gzipped tiles on the client, unpacked only to apply a diff.** It saves
  the space, but the client must then gzip to the very bytes that
  publish did, which ties both to one version of one library.
- **Mutable paths per archive** (`/fi/9/290/131.pmtiles`). Every
  publish needs a purge, a stale edge serves a mix of releases, and a
  client cannot tell an update from the same bytes.
- **Signed URLs per object**, minted by a service of ours. Same edge
  check, but every fetch first asks our service, which then has to be up
  for anyone to download anything.
- **Signed tokens from the start.** They need an issuer, a key to
  rotate, and an expiry clients renew, all for a few people a list of
  keys serves as well. They are where the permission check goes next.
- **A public bucket, no permission.** Fine for the open data alone; it
  leaves nothing between a nonfree source and its license, or between a
  scraper and our bandwidth bill.
- **S3 behind CloudFront.** The same design works there, but every byte
  out past 1 TB a month costs; see Cost.

## Cross-cutting

- **Cost.** Prices are Cloudflare's own documentation **(verified)**:
  R2 storage $0.0185 per GB-month (its price from 2027), egress free,
  10 million reads a month free and $0.36 per million after; the
  Workers paid plan $5 a month for 10 million requests.

  The bill is the plan and storage, whatever the traffic. Finland,
  about 61 GB, is $1.13 a month, so $6.13 in all. A person's month is a
  handful of requests (the manifest, a few dozen archives, the odd
  resumed download), so even a thousand people stay inside both
  allowances. Per person a month **(estimate)**:

  | people | per person |
  |---|---|
  | 10 | $0.61 |
  | 100 | $0.061 |
  | 1,000 | $0.0061 |

  Every new region, and every release, adds its new objects' storage to
  the fixed sum, since nothing is deleted; nothing is added per
  person. For contrast, S3 behind CloudFront, at 1 TB a month free then
  about $0.085 per GB in Europe and North America **(verified via
  search, not AWS's own page)**: a person taking 3 GB a month costs
  nothing up to about 300 people and $0.17 each at 1,000; a person
  taking all of Finland once costs $4.30 each at 100 and $4.60 each at
  1,000 **(estimate)**.
- **Licensing.** Each archive's licenses and attribution reach the
  client with it, in the manifest. Inside the archive, correcting one would
  change its hash, and every phone would fetch it again.
- **Privacy.** The service learns which archives a key's holder fetched,
  which can say where they mean to go. Edge logs keep whose key it was
  and the object, nothing finer, and only as long as abuse needs.
- **Observability.** One structured log line per publish (region,
  release, objects new and kept, bytes, outcome), and the edge's hit
  ratio.

## Milestones

Each ends in something that can be shown with `curl` or the app.

1. **A tracer bullet: one archive, served.** The app, publish and the
   Worker are in the code and work against each other on one machine.
   A client learns of a newer archive by asking for the manifest again
   and comparing hashes; nothing else tells it.
   - chart.chartta.fi serves the test area's archives from the edge to
     the app on a phone; a second fetch is a cache hit.
2. **A release published.** Publish takes a release of unpacked archives
   and uploads only its new objects, manifest last.
   - A second publish of the same release uploads nothing.
   - The app on a phone draws a sheet it fetched whole as zstd, and an
     older app still fetches the gzipped one.
3. **An update as a diff.** Publish takes the earlier releases too.
   - A phone with last week's sheet has today's after fetching well under a
     tenth of it, and the archive has the hash the manifest names.
   - A phone whose version has no diff fetches the whole.
