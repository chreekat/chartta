# Plan: chart.chartta.fi, the map data source

A living document. It says what we intend to build and why; it carries no
history. Nothing in it exists yet. What gets built leaves this file: its
code and tests describe it, and only a decision that ripples widely gets
a few lines in [ARCHITECTURE.md](../ARCHITECTURE.md).

Claims are tagged **(verified)** when checked against a source,
**(estimate)** when they are arithmetic from such sources, and
**(unverified)** when they are recalled and not yet checked.

## Context

[map-data.md](map-data.md) plans what the phone holds: a country's
overview tier, and detail in sheets that the user's routes select. It
needs only "fetch this sheet from a base URL", and leaves open what is
behind that URL. Today nothing is: a laptop crawls MML and Mapterhorn for
one bounding box, and `adb push` carries the result.

chart.chartta.fi is what is behind it. It is not a chartta feature but a
data source chartta is its first client of: it turns upstream map data
(MML, Mapterhorn, and whatever Britain and Portugal end up on) into
sheets and overviews, keeps them, and serves them to whoever may have
them.

Three things make this harder than a bucket of files:

- **Upstream is small and free.** MML gives a key away and Mapterhorn is
  a volunteer project. Every user fetching from them, or a rebuild that
  re-crawls what did not change, spends their goodwill.
- **The data is big and mostly unchanging.** Finland's detail is about
  60 GB **(estimate, from map-data.md)**, and a sheet a phone fetched a
  year ago is usually still right. Serving it should cost a CDN cache hit,
  not an origin read.
- **Not all of it is ours to give to everyone.** The open sources need
  attribution; a nonfree map for Britain, still on the table, would need
  its license honored per user. And bandwidth anyone can pull is a bill
  anyone can run up.

## Goals

- Upstream sees each of its tiles fetched once per upstream release, by
  us, never because of a user.
- A sheet is fetched with one request, answered from a CDN edge almost
  always, and its bytes are checked on the phone against what was asked
  for.
- Who may fetch what is decided at the edge, without a round trip to
  anything of ours.
- A new region costs a bounding box and, if it has a new upstream, one
  harvester; the grid, the build, the publishing and the serving are the
  same everywhere on Earth.
- A rebuild that changes nothing uploads nothing, and a phone holding a
  sheet never downloads the same sheet again.
- Every app build ever released can read what the service serves today.
- Every object carries its sources' attribution and license.

## Non-goals

- What the phone keeps, selects or removes: that is map-data.md.
- A tile server. The service serves whole sheets and overviews, never a
  tile at a time, because the app never draws from the network
  (ARCHITECTURE.md, decision 4).
- User accounts, sign-up, payment, and permission finer than "may
  fetch". The first users are the author and a few technically savvy
  friends; permission is a hole in the design that a simple check fills
  for now.
- Choosing the map for Britain and Portugal, and styling vector tiles.
  The design takes any source; which one is map-data.md's open question.
- Live updates. Upstream changes reach the service on a schedule measured
  in weeks.

## Design

Four stages, each a one-shot job that reads the previous one's output:

    upstream ──harvest──▶ mirror ──build──▶ objects ──publish──▶ origin ◀── edge ◀── phone

**Harvest: the only thing that talks to upstream.** One harvester per
kind of upstream, each writing into the mirror, a private store of
upstream data exactly as fetched, keyed by source and release:

- a WMTS crawler (MML's raster `maastokartta`, today's `crawl.dart`);
- a PMTiles range extract (Mapterhorn, today's `elevation.dart`);
- a bulk file download (MML's topographic database for the vector map,
  OpenStreetMap extracts), as they come.

Each harvester is polite by construction: a bounded rate and
concurrency, a stop on 429 or 5xx that honors `Retry-After` (today's
crawler stops but ignores it), a `User-Agent` naming chartta and a
contact URL, and a refresh that fetches only what upstream says changed.
Mapterhorn's catalog is versioned, so a refresh is a new version cut out
again **(verified for 0.0.13, from map-data.md)**. How MML signals change
is open, below. Because the mirror outlives upstream, a source going
away or changing its terms costs new data, not the data we have.

**Build: a sheet is a pure function of its inputs.** A sheet is a cell of
one global grid: the Web Mercator tiles of a single zoom, so a cell is
named `z/x/y` like any tile and the same arithmetic that finds a tile
finds a sheet. The app uses that arithmetic to find a route's sheets,
so it is defined once, in a Dart package both import. The build reads
the mirror and writes one PMTiles archive per cell (map and elevation;
whether one file or two is map-data.md's open question) and one per
country overview.

Every build records its recipe: the cell, each source and its release,
and the build's own version. The recipe's hash decides whether to build
at all: a cell whose recipe is unchanged is not rebuilt, so the build
need not be byte-for-byte reproducible for an unchanged cell to stay
unchanged.

**Objects are immutable and content-addressed.** An archive is stored
under the SHA-256 of its bytes. Nothing at such a path ever changes, so
it is cached forever at every layer (`Cache-Control: public,
max-age=31536000, immutable`), an unchanged sheet across releases is one
object, the phone verifies what it got against the name it asked for,
and an interrupted download resumes with a range request.

**One small mutable thing per region: the manifest.** A JSON document
listing each cell's object path, hash, size, recipe, and its sources'
licenses and attribution, plus the overview's. It is the only path whose content
changes, so it alone has a short cache life with
`stale-while-revalidate`; the app reads it to learn what exists and what
changed. It obeys the same rule as the app's store (ARCHITECTURE.md,
decision 8): fields are only ever added, and a reader ignores what it
does not know. Breaking that would need a new path prefix and serving
both.

**URL layout.**

    /v1/<region>/manifest.json          mutable, short TTL
    /v1/o/<sha256>                      immutable, forever

The manifest names each object by its path, so the object layout can
change, say to put a license class in it, without an old app noticing.

**Permission is one check at the edge, a hole to fill later.** Every
request passes through a single function at the edge, "may this request
have this path?", and then is served from cache. The credential is never
part of the cache key, so everyone shares one cached copy; nothing of
ours is called per request, and the origin bucket is readable only by
the edge.

To start, the function looks the request's bearer key up in a short list
kept in the edge's configuration: one random key per person, handed over
by hand, revoked by deleting it. That is enough for a handful of people
who can paste a key into the app. When there are more people, or a
source whose license limits who may have it, the same function checks a
signed, expiring token naming what its holder may fetch instead, and
nothing else in the design changes.

The key matters only while fetching. A sheet on the phone is never
re-checked, so losing access never takes a map away in the field.

**Publish uploads only new objects, then the manifest.** Objects first,
manifest last, so no manifest names an object that is not there. An
object no manifest has named for a grace period is deleted; the period
outlasts the longest an app could sit on an old manifest before
fetching, which is open.

**Serving on Cloudflare: R2 behind a Worker.** It is the one provider at
hand with both a global edge and free egress from its own storage. AWS
and Google charge for every byte out; Hetzner and Vultr have no edge.
Cloudflare's terms forbid serving large files through its CDN except
from its own paid services, R2 named among them, so this arrangement is
the allowed one **(verified via Cloudflare's 2023 blog post on its
terms, read through a search, not the terms themselves)**. R2 speaks
the S3 API and the Worker is one function, so leaving costs a rewrite
of that function and a bulk copy.

**Every object is at most 512 MB**, the largest file Cloudflare caches
below its Enterprise plan; the Worker's Cache API has the same limit,
and a Worker's response has none **(verified)**. A sheet is well under
it. Finland's overview, about 1 GB, is not, so an overview is published
in pieces.

**Where it runs.** Harvest, build and publish are one-shot programs that
run on the laptop until a region's refresh is routine, then on a
schedule outside the programs (architecture-defaults: scheduled work),
on a Hetzner server: cheap disk and CPU, and 20 TB of traffic a month
included in the EU, €1 per TB past it **(verified via search)**. The
mirror lives on its disk. In R2, a tile per object would cost $4.50 per
million writes, a few dollars per country per harvest **(estimate)**,
for data only the build reads. The programs stay in Dart, in
`pipeline/`, to share the grid with the app; the Worker is JavaScript,
and does the permission check and nothing else.

## Alternatives considered

- **Serving tiles, not sheets** (a tile server or PMTiles over HTTP).
  The app draws only from local archives; tile requests would multiply
  requests by thousands per sheet and make the cache's hit rate the
  product's latency.
- **Proxying upstream on demand.** Cheaper to start, but every cache
  miss is an upstream hit, and MML's key would sit in a server whose
  traffic users drive.
- **Mutable paths per sheet** (`/fi/sheets/9/290/131.pmtiles`). Every
  rebuild needs a purge, a stale edge serves a mix of releases, and the
  phone cannot tell an update from the same bytes.
- **Signed URLs per object**, minted by a service of ours. Same edge
  check, but every fetch first asks our service, which then has to be up
  for anyone to download anything.
- **Signed tokens from the start.** They need an issuer, a key to
  rotate, and an expiry the app renews, all for a few people a list of
  keys serves as well. They are where the permission check goes next.
- **A public bucket, no permission.** Fine for the open data alone; it
  leaves nothing between a nonfree source and its license, or between a
  scraper and our bandwidth bill.
- **A grid per country in its own projection.** The national grids fit
  the national maps better, but every new country would need its own
  arithmetic in the app, and a route across a border would straddle two.
  The cost of one Web Mercator grid is that a cell's ground size varies
  with the cosine of latitude: about twice as wide in Portugal as in
  Lapland **(estimate)**.

## Cross-cutting

- **Cost.** About 60 GB per country of detail stored once **(estimate)**,
  about $1.10 a month in R2 at $0.0185 per GB-month, its price from
  2027; egress from R2 is free, and a read costs $0.36 per million
  past 10 million a month free **(verified)**. The Worker's check fits
  the free plan (100,000 requests a day, 10 ms of CPU each) and the paid
  one is $5 a month for 10 million **(verified)**. For comparison,
  CloudFront gives 1 TB a month free, then about $0.085 per GB in Europe
  and North America **(verified via search, not AWS's own page)**: ten
  people each loading Finland once is within the free tier, and a
  hundred is about $430.
- **Licensing.** The manifest and every archive's metadata carry their
  sources' attribution, and the app shows it. CC BY 4.0 and the OGL ask
  for attribution only **(verified for the elevation sources, from
  map-data.md)**.
- **Privacy.** The service learns which sheets a key's holder fetched,
  which is where they mean to walk. Edge logs keep whose key it was and
  the object, nothing finer, and only as long as abuse needs.
- **Observability.** One structured log line per harvest, build and
  publish run (source, release, cells touched, bytes, outcome), and the
  edge's hit ratio.

## Open questions

- **How MML signals change.** Whether its WMTS answers conditional
  requests, and how often `maastokartta` changes, are unchecked. Without
  either, a refresh is a full re-crawl, and its cadence has to be rare.
- **MML's rate limits** for an API key are unchecked.
- **How an overview splits** under 512 MB: by band of zooms, or by a
  coarser cell of the same grid.
- **Cloudflare's terms, first hand.** The CDN section of its
  Service-Specific Terms has not been read directly; this session's
  network could not reach it.
- **The grace period** before an unreferenced object is deleted.
- **Repository.** Whether the service grows in this repository's
  `pipeline/` or moves to its own once it has a client besides chartta.

## Milestones

Each ends in something that can be shown with `curl` or on the phone.

1. **A tracer bullet: one sheet, served.** The whole path, built by hand.
   - Publish uploads today's test-area archives content-addressed, with a
     manifest.
   - chart.chartta.fi serves them from a CDN edge; a second fetch is a
     cache hit.
   - A key on the edge's list fetches; no key or an unknown one gets a
     401.
2. **A polite mirror.** Harvest replaces the laptop crawl.
   - The WMTS and PMTiles harvesters write into the mirror, resumable,
     honoring `Retry-After`, with a `User-Agent`.
   - A second harvest of an unchanged release fetches nothing.
3. **A country in sheets.**
   - The grid is one package that the app and the pipeline import.
   - Build writes every cell of Finland and its overview from the
     mirror, skipping cells whose recipe is unchanged.
   - Publish uploads only new objects; the manifest lists them all.
   - map-data.md's milestone 3 fetches from here.
4. **A refresh on a schedule.** A new upstream release reaches the
   manifest with no one at the laptop, and objects no longer named are
   deleted after the grace period.
5. **A second country**, once map-data.md picks its map: a bounding box
   and, if needed, one harvester.
