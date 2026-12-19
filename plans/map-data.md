# Plan: map data on the phone, elevation included

A living document. It says what we intend to build and why; it carries no
history. Nothing in it exists yet. What gets built leaves this file: its
code and tests describe it, and only a decision that ripples widely gets
a few lines in [ARCHITECTURE.md](../ARCHITECTURE.md).

Claims are tagged **(verified)** when checked against a source on
2026-12-19, and **(estimate)** when they are arithmetic from such sources
rather than measurements.

## Context

The app shows one map archive, built on a laptop for one bounding box and
pushed to the phone by hand. It knows no elevations: the point review's
altitude is blank, and the planned ETE assumes flat ground.

A phone cannot hold a detailed map of everywhere worth hiking. The raster
map to zoom 15 is about 150-200 MB per 1,000 km², about 60 GB for Finland
**(estimate)**. So the phone holds part of the map, and something decides
which part.

The first regions of interest are Finland, Britain and mainland Portugal.

## Goals

- Every place the phone has a detailed map of, it has an elevation for.
- A route planned at home has its map and elevations on the phone in the
  field, without the user naming regions.
- The whole country can be looked at and planned on before any detail is
  loaded.
- Nothing the user relies on leaves the phone without the user asking.
- Where the detailed map ends is visible on the map.
- A new country costs a bounding box, not a new elevation pipeline.
- A route's planned ETE and ETA count its climbs and descents.

## Non-goals

- Elevation finer than about 10 m on the ground. The format leaves room
  for it; 3D terrain would be the reason to add it.
- Hillshade, contours of our own, and a tilted or 3D map. They draw from
  the same elevation data and can follow; none is planned here.
- The map source for Britain and Portugal. It is open; see below.
- Where the sheets are hosted. It is open; see below.
- Nonfree elevation data. Open data covers the three regions; the gap is
  the Scottish Highlands, which Scotland's own LiDAR program is flying
  through July 2027 **(verified)**.

## Design

**Elevation comes with the map.** At about 10 m it is 5-15 MB per
1,000 km², a twentieth to a tenth of the raster map over the same ground
**(estimate)**, so it is never loaded or dropped apart from the map.

**An overview tier per country.** The low zooms of a whole country, map
and elevation, loaded once: about 1 GB for Finland to zoom 12
**(estimate)**. It is what a route is planned on.

**Detail in sheets.** A sheet is a square of our tile grid, some 20-40 km
across, holding the detailed map and the elevation of that ground. It is
the one unit that is built, hosted, fetched, kept and removed.

**The route selects sheets.** Loading a route's map fetches every sheet
the route touches and their neighbors, so the ways off the route are
there too. A sheet can also be picked by hand on the overview. Either is
an action the user takes; the map fetches nothing by itself.

**No automatic eviction.** A sheet a saved route needs stays while the
route does. Any sheet leaves only when the user removes it.

**A visible end of detail.** The map shows which ground has a sheet and
which has only the overview, and an elevation that is missing reads as
missing.

**Elevation from Mapterhorn.** Mapterhorn publishes open terrain models
merged into Terrarium-encoded tiles in PMTiles: the planet at zoom 0-12
in 512-pixel tiles, deeper zooms in regional files. Its catalog (version
0.0.13) carries MML's 2 m model, DGT's LiDAR model of mainland Portugal,
the Environment Agency's 1 m composite of England, Wales's 1 m model and
Scotland's Phase 1 LiDAR, each a terrain model under CC BY 4.0 or the
OGL, and its download server answers range requests **(verified)**. Zoom
12 is about 9.5 m a pixel in Finland, 11 m in Britain and 15 m in
Portugal. The pipeline cuts a bounding box out with `pmtiles extract` and
keeps what it cut, so the phone and our hosting never depend on
Mapterhorn being up. Outside those sources Mapterhorn falls back to
Copernicus GLO-30, a 30 m surface model that reads treetops, not ground.

**Reading an elevation.** The domain code gets one function, from a
`Place` to an elevation or to "no data", over tiles decoded on the phone.
The same archive is what MapLibre reads for hillshade and terrain, should
they come.

Heights are above each country's own sea-level datum (N2000, Newlyn,
Cascais). They differ by decimeters, which is ignored. A GPS altitude is
above the ellipsoid, tens of meters off, and would need a geoid model
before it is shown beside these.

## Alternatives considered

- **Regions managed by hand**, as in OsmAnd. Workable, but the regions
  are large and unrelated to the trip, and the user does the bookkeeping.
- **A corridor around the route**, as Google Maps downloads. Too tight: a
  bail-out leaves it.
- **A cache that evicts by itself.** A map that is gone in the field is
  the surprise this app exists to prevent.
- **Elevation only at waypoints.** Saves almost nothing next to the map,
  and a topo map without an official raster needs contours from the
  terrain model anyway.
- **Our own pipeline per national terrain model.** The reprojection and
  mosaicking Mapterhorn already does, three times over.

## Open questions

- **The map for Britain and Portugal.** Neither has an open official
  topo raster that we know of. Candidates are OS OpenData and
  OpenStreetMap, likely with contours made from the elevation data.
  Nonfree maps are on the table here.
- **Hosting.** A static bucket, a CDN, a server of our own, or a mix. The
  app needs only "fetch this sheet from a base URL", so the choice can
  wait; until then sheets reach the phone by `adb push`.
- **The sheet's size and form.** How large a square, and whether its map
  and elevation are one file or two kept together.
- **Scotland beyond the LiDAR.** Whether Mapterhorn's entry covers more
  than Phase 1 is unchecked. Where it does not, the choice is between
  its Copernicus fallback and patching in OS Terrain 50, a 50 m terrain
  model.
- **Sizes.** Every size above is an estimate; milestone 1 measures the
  elevation ones.

## Milestones

Each ends in something that can be shown on the phone.

1. **A waypoint's review shows its elevation.** A tracer bullet through
   the whole path, for one area.
   - The pipeline cuts an elevation archive for a bounding box out of
     Mapterhorn.
   - The app reads the elevation of a place from that archive.
   - The point review shows it, and shows nothing where there is none.
2. **The map comes in sheets.**
   - The pipeline builds a sheet: the map and elevation of one square.
   - The app draws and reads from every sheet it holds.
   - The map shows where detail ends.
3. **A country can be planned on with no sheet loaded.**
   - The pipeline builds a country's overview tier.
   - The app draws the overview under the sheets.
4. **Loading a route brings its sheets.**
   - The app fetches a sheet from a base URL.
   - A route names the sheets it needs, neighbors included, and one key
     fetches those missing.
   - Sheets can be picked and removed by hand; one a saved route needs
     says so before it goes.
5. **Britain and Portugal have a map**, once its source is chosen.
6. **A route's ETE and ETA count the climb.** It needs only milestone 1,
   so it can come sooner.
   - A leg's ascent and descent are read from the elevations along it.
   - The planned pace counts them; by which rule is open.
