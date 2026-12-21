# Plan: sourcing and processing map data for chart.chartta.fi

A living document. It says what we intend to build and why; it carries no
history. Nothing in it exists yet. What gets built leaves this file: its
code and tests describe it, and only a decision that ripples widely gets
a few lines in [ARCHITECTURE.md](../ARCHITECTURE.md).

Claims are tagged **(verified)** when checked against a source,
**(estimate)** when they are arithmetic from such sources, and
**(unverified)** when they are recalled and not yet checked.

## Context

[chart-chartta-fi.md](chart-chartta-fi.md) plans how map data is
delivered: it takes a release of archives and serves it. This plan is
where a release comes from: upstream map data (MML, Mapterhorn, and
whatever Britain and Portugal end up on) turned into the sheets and
overviews [map-data.md](map-data.md) asks for. Today a laptop crawls MML
and Mapterhorn for one bounding box.

Upstream is small and free. MML gives a key away and Mapterhorn is a
volunteer project. Every re-crawl of what did not change spends their
goodwill.

## Goals

- Upstream sees each of its tiles fetched once per upstream release, by
  us, never because of a user.
- A new region costs a bounding box and, if it has a new upstream, one
  harvester; the grid and the build are the same everywhere on Earth.
- A rebuild that changes nothing produces a release delivery publishes
  nothing new from.

## Non-goals

- Serving, permission and hosting: chart-chartta-fi.md.
- Choosing the map for Britain and Portugal, and styling vector tiles.
  The design takes any source; which one is map-data.md's open question.
- Live updates. Upstream changes reach a release on a schedule measured
  in weeks.

## Design

    upstream ──harvest──▶ mirror ──build──▶ release ──▶ delivery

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
whether one file or two is map-data.md's open question) and a country's
overview in pieces, each archive within delivery's size limit.

Every build records its recipe: the cell, each source and its release,
and the build's own version. The recipe's hash decides whether to build
at all: a cell whose recipe is unchanged is not rebuilt, so the build
need not be byte-for-byte reproducible for an unchanged cell to stay
unchanged.

**A release is what delivery takes**: the archives of a region, and a
description naming each one's cell, recipe, and sources' licenses and
attribution.

**Where it runs.** Harvest and build are one-shot programs that run on
the laptop until a region's refresh is routine, then on a schedule
outside the programs (architecture-defaults: scheduled work), on a
Hetzner server: cheap disk and CPU, and 20 TB of traffic a month
included in the EU, €1 per TB past it **(verified via search)**. The
mirror lives on its disk. In R2, a tile per object would cost $4.50 per
million writes, a few dollars per country per harvest **(estimate)**,
for data only the build reads. The programs stay in Dart, in
`pipeline/`, to share the grid with the app.

## Alternatives considered

- **Proxying upstream on demand.** Cheaper to start, but every cache
  miss is an upstream hit, and MML's key would sit in a server whose
  traffic users drive.
- **A grid per country in its own projection.** The national grids fit
  the national maps better, but every new country would need its own
  arithmetic in the app, and a route across a border would straddle two.
  The cost of one Web Mercator grid is that a cell's ground size varies
  with the cosine of latitude: about twice as wide in Portugal as in
  Lapland **(estimate)**.

## Cross-cutting

- **Observability.** One structured log line per harvest and build run
  (source, release, cells touched, bytes, outcome).

## Open questions

- **How MML signals change.** Whether its WMTS answers conditional
  requests, and how often `maastokartta` changes, are unchecked. Without
  either, a refresh is a full re-crawl, and its cadence has to be rare.
- **MML's rate limits** for an API key are unchecked.
- **How an overview splits**: by band of zooms, or by a coarser cell of
  the same grid.
- **Repository.** Whether this grows in this repository's `pipeline/` or
  moves to its own.

## Milestones

1. **A polite mirror.** Harvest replaces the laptop crawl.
   - The WMTS and PMTiles harvesters write into the mirror, resumable,
     honoring `Retry-After`, with a `User-Agent`.
   - A second harvest of an unchanged release fetches nothing.
2. **A country in sheets.**
   - The grid is one package that the app and the pipeline import.
   - Build writes a release of every cell of Finland and its overview
     from the mirror, skipping cells whose recipe is unchanged.
3. **A refresh on a schedule.** A new upstream release becomes a new
   release of ours with no one at the laptop.
4. **A second country**, once map-data.md picks its map: a bounding box
   and, if needed, one harvester.
