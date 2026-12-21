# Plan: chart.chartta.fi, delivering map data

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
behind that URL. Today nothing is: `adb push` carries one archive.

chart.chartta.fi is what is behind it. It is not a chartta feature but a
data source chartta is its first client of. It takes releases of sheets
and overviews from a separate project,
[chart-sourcing.md](chart-sourcing.md), and serves them to whoever may
have them.

Two things make this harder than a bucket of files:

- **The data is big and mostly unchanging.** Finland's detail is about
  60 GB **(estimate, from map-data.md)**, and a sheet a phone fetched a
  year ago is usually still right. Serving it should cost a CDN cache hit,
  not an origin read.
- **Not all of it is ours to give to everyone.** The open sources need
  attribution; a nonfree map for Britain, still on the table, would need
  its license honored per user. And bandwidth anyone can pull is a bill
  anyone can run up.

## Goals

- A sheet is fetched with one request, answered from a CDN edge almost
  always, and its bytes are checked on the phone against what was asked
  for.
- Who may fetch what is decided at the edge, without a round trip to
  anything of ours.
- Publishing a release uploads only what no earlier release had, and a
  phone holding a sheet never downloads the same sheet again.
- Every app build ever released can read what the service serves today.
- Every object carries its sources' attribution and license.
- Serving costs about the same for a thousand people as for ten.

## Non-goals

- Where releases come from: chart-sourcing.md.
- What the phone keeps, selects or removes: map-data.md.
- A tile server. The service serves whole sheets and overviews, never a
  tile at a time, because the app never draws from the network
  (ARCHITECTURE.md, decision 4).
- User accounts, sign-up, payment, and permission finer than "may
  fetch". The first users are the author and a few technically savvy
  friends; permission is a hole in the design that a simple check fills
  for now.

## Design

    release ──publish──▶ R2 ◀── Worker ◀── phone

**A release comes in; delivery does not look inside it.** A release is a
region's archives and a description naming each one's cell, recipe, and
sources' licenses and attribution (chart-sourcing.md). Delivery asks
only that every archive be at most 512 MB, the reason below.

**Objects are immutable and content-addressed.** An archive is stored
under the SHA-256 of its bytes. Nothing at such a path ever changes, so
it is cached forever at every layer (`Cache-Control: public,
max-age=31536000, immutable`), an unchanged sheet across releases is one
object, the phone verifies what it got against the name it asked for,
and an interrupted download resumes with a range request.

**One small mutable thing per region: the manifest.** A JSON document
listing each cell's object path, hash and size, plus the release
description's recipe, licenses and attribution, and the overview's
pieces. It is the only path whose content changes, so it alone has a
short cache life with `stale-while-revalidate`; the app reads it to
learn what exists and what changed. It obeys the same rule as the app's
store (ARCHITECTURE.md, decision 8): fields are only ever added, and a
reader ignores what it does not know. Breaking that would need a new
path prefix and serving both.

**URL layout.**

    /v1/<region>/manifest.json          mutable, short TTL
    /v1/o/<sha256>                      immutable, forever

The manifest names each object by its path, so the object layout can
change, say to put a license class in it, without an old app noticing.

**Publish uploads only new objects, then the manifest.** Objects first,
manifest last, so no manifest names an object that is not there. An
object no manifest has named for a grace period is deleted; the period
outlasts the longest an app could sit on an old manifest before
fetching, which is open. Publish is a one-shot program that runs where
the release was built.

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

**Serving on Cloudflare: R2 behind a Worker.** It is the one provider at
hand with both a global edge and free egress from its own storage. AWS
and Google charge for every byte out; Hetzner and Vultr have no edge.
Cloudflare's terms forbid serving large files through its CDN except
from its own paid services, R2 named among them, so this arrangement is
the allowed one **(verified via Cloudflare's 2023 blog post on its
terms, read through a search, not the terms themselves)**. R2 speaks
the S3 API and the Worker is one function in JavaScript, so leaving
costs a rewrite of that function and a bulk copy.

**Every object is at most 512 MB**, the largest file Cloudflare caches
below its Enterprise plan; the Worker's Cache API has the same limit,
and a Worker's response has none **(verified)**. A sheet is well under
it; an overview comes in pieces.

## Alternatives considered

- **Serving tiles, not sheets** (a tile server or PMTiles over HTTP).
  The app draws only from local archives; tile requests would multiply
  requests by thousands per sheet and make the cache's hit rate the
  product's latency.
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
- **S3 behind CloudFront.** The same design works there, but every byte
  out past 1 TB a month costs; see Cost.

## Cross-cutting

- **Cost.** Prices are Cloudflare's own documentation **(verified)**:
  R2 storage $0.0185 per GB-month (its price from 2027), egress free,
  10 million reads a month free and $0.36 per million after; Workers
  free for 100,000 requests a day at 10 ms of CPU each, or $5 a month
  for 10 million.

  The bill is storage, whatever the traffic. Finland, about 61 GB, is
  $1.13 a month. A person's month is a handful of requests (the
  manifest, a few dozen sheets, the odd resumed download), so even a
  thousand people stay inside both free allowances. Per person a
  month **(estimate)**:

  | people | free Worker plan ($1.13) | paid Worker plan ($6.13) |
  |---|---|---|
  | 10 | $0.11 | $0.61 |
  | 100 | $0.011 | $0.061 |
  | 1,000 | $0.0011 | $0.0061 |

  Every new country adds its storage to the fixed sum and nothing per
  person. For contrast, S3 behind CloudFront, at 1 TB a month free then
  about $0.085 per GB in Europe and North America **(verified via
  search, not AWS's own page)**, a person taking 3 GB a month (an
  overview and a trip's sheets) costs nothing up to about 300 people
  and $0.17 each at 1,000; a person taking all of Finland once costs
  $4.30 each at 100 and $4.60 each at 1,000 **(estimate)**.
- **Licensing.** The manifest and every archive's metadata carry their
  sources' attribution, and the app shows it.
- **Privacy.** The service learns which sheets a key's holder fetched,
  which is where they mean to walk. Edge logs keep whose key it was and
  the object, nothing finer, and only as long as abuse needs.
- **Observability.** One structured log line per publish (region,
  release, objects new and kept, bytes, outcome), and the edge's hit
  ratio.

## Open questions

- **Cloudflare's terms, first hand.** The CDN section of its
  Service-Specific Terms has not been read directly; this session's
  network could not reach it.
- **The grace period** before an unreferenced object is deleted.
- **Repository.** Whether delivery lives in this repository or its own.

## Milestones

Each ends in something that can be shown with `curl` or on the phone.

1. **A tracer bullet: one sheet, served.** The whole path, built by hand.
   - Publish uploads today's test-area archives content-addressed, with a
     manifest.
   - chart.chartta.fi serves them from the edge; a second fetch is a
     cache hit.
   - A key on the edge's list fetches; no key or an unknown one gets a
     401.
2. **A release published.** Publish takes a release from
   chart-sourcing.md and uploads only its new objects, manifest last; a
   second publish of the same release uploads nothing. map-data.md's
   milestone 3 fetches from here.
3. **Old objects go.** An object no manifest has named for the grace
   period is deleted.
