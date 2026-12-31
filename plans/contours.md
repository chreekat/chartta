# Plan: contours on the map

A living document, like [map-data.md](map-data.md): what gets built leaves
it.

Claims are tagged **(verified)** when checked on 2026-12-31 against the
source linked, **(measured)** when they come from a trial cut that day, and
**(estimate)** otherwise.

## Context

Outside Finland the map is OpenStreetMap's, which has no contours, so a hill
in view can't be matched to the map. The app has elevations, but shows them
only as numbers at waypoints.

## Goals

- A hiker looking at a hill can find it on the map by its shape.
- The steepness of a climb ahead reads from the spacing of the lines.
- Routes can be planned around the ground, zoomed out as well as in.
- With all of France on the display, the Alps show.
- The lines never make the rest of the map harder to read.

## Non-goals

- Finland. MML's raster has its contours drawn in already.
- Hillshade.
- Marks for knolls, pits and gullies that the lines miss.

## Design

**The pipeline traces the lines, and they are a third archive of a sheet,**
beside the map and the elevations, on every grid. They are traced from the
elevations of the deepest zoom the sheet is drawn from, lightly smoothed, with GDAL, and
tiled with tippecanoe. Each sheet is traced with a margin of its neighbors'
ground, so that lines meet at its edges. A trial sheet over Dartmoor, 2,400
km², took under a minute and came to 9 MB, and
the overview of the whole world to 7.5 MB **(measured)**.

**Spacing goes by zoom.** Every fifth line is heavier. The steps are chosen
so that, from zoom 11 in, lines on a 25% slope stay about 7 px or more apart
**(estimate)**; zoomed out they run closer in high mountains, which then stand
out from hills. They are there to be changed after a look at the phone.

| zoom | a line every | a heavier one every |
|---|---|---|
| 0 | 1000 m | 5000 m |
| 4 | 500 m | 2500 m |
| 6 | 200 m | 1000 m |
| 8 | 100 m | 500 m |
| 10 | 50 m | 250 m |
| 12 | 20 m | 100 m |
| 13 | 10 m | 50 m |
| 14 and in | 5 m | 25 m |

OS Explorer maps use 5 m, or 10 m in mountains
([OS](https://osmaps.com/discover/guides/understanding-map-contour-lines-for-beginners/)),
and orienteering maps 5 m with every fifth line heavier
([ISOM](https://omapwiki.orienteering.sport/specifications/isom/))
**(verified)**.

**Lines cover the color of the land and nothing else.** They go over woods,
fields and moor, and under water, buildings, roads, paths and names.
What professional maps do points that way **(verified)**:

- OS wants contours in a neutral color, visible without overpowering other
  features, and breaks a line where its height is written
  ([OS cartography guide](https://docs.os.uk/more-than-maps/geographic-data-visualisation/guide-to-cartography/relief-representation)).
- USGS does not let contours cross water
  ([SIR 2012-5167](https://pubs.usgs.gov/publication/sir20125167)).
- Orienteering maps break contours around small knolls and gullies, and
  write a height only where it hides no other detail
  ([ISOM 101](https://omapwiki.orienteering.sport/symbols/101-contour/),
  [102](https://omapwiki.orienteering.sport/symbols/102-index-contour/)).
- HERE's map tiles rank contours above woods and below road bridges
  ([contours](https://docs.here.com/map-rendering/docs/contours),
  [land](https://docs.here.com/map-rendering/docs/layers-landuse),
  [roads](https://docs.here.com/map-rendering/docs/layers-roads)).

No source found says outright what goes on top where a contour meets a path
or a building; that they stay above is our choice. Drawing water over the
lines also hides the false ones that the elevation data has out at sea.

**Heights are written on the heavier lines only,** along the line, with a
halo that breaks it. MapLibre places them and leaves out any that would
collide; names and peaks win over them. USGS labels only its heavier
lines too
([USGS](https://www.usgs.gov/ngp-standards-and-specifications/us-topo-cartographic-specifications-elevation))
**(verified)**. On OS maps the numbers read uphill; whether MapLibre can do
that is untried, and the first version does without.

**Brown, dimmed with the rest of the map.** USGS's browns to start: 0xb38659,
and 0x915828 for the heavier lines.

**Always on, with a temporary key to turn them off.** CONTOURS is on UTIL,
boxed while they are on, and goes away once they have proven themselves.

**A phone that has the map gets the contours by itself.** The app already
fetches elevations for a map it holds; contours follow by the same rule,
after the maps, the finest first, and before the elevations.

## Is the elevation data good enough?

For the shape of a hill, yes; for its very top, not quite. Lines from a 12 m
grid, what we cut today, were compared with lines from a 3 m grid of the same
LiDAR **(measured)**, on an older copy of the Environment Agency's data
because Mapterhorn could not be reached from where the trial ran:

| hill | typical difference | highest point, 3 m grid | 12 m grid |
|---|---|---|---|
| High Willhays | 0.6 m | 620.2 m | 617.7 m |
| Glastonbury Tor | 0.8 m | 158.6 m | 153.5 m |

Spurs, valleys and steepness match. Narrow tops are cut down, so the Tor
loses its last 5 m line. On cliffs the two differ by several meters, where
the lines run together anyway. Unsmoothed, the 12 m grid also shows seams
between tiles as false lines.

So the first version uses the elevations we have. If tops look wrong on the
ground, the lines can be traced from Mapterhorn's deeper regional files
without the phone carrying finer elevations.

## Alternatives considered

- **Tracing on the phone from the elevations.** No new archive, but the map
  library can't do it, and it would cost battery on every move.
- **Contours inside the map archive.** One file fewer, but every new daily
  OpenStreetMap cut would need them merged in again, and a phone that has
  the map would have to fetch it all again to get them.

## Cross-cutting

- **The Haskell app.** [PLAN.md](../PLAN.md) replaces the app but not the
  pipeline or the service, so the archives carry over, and the style does as
  data. Only the fetching and the key are written twice.
- **Credit.** The elevation sources are already on the LICENSE page. Drawn
  contours make them visible map data, so their wording needs a check before
  the app reaches others.

## Milestone: contours on the phone, southwest England

The pipeline, the service and the app have them. What is left is to look.

Demo: at Wincanton, zoom from the county in to one hill, and match it to the
hill out of the window. What it looks like there sets the spacing, weight and color.
