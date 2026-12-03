# Chartta: vision and principles

A living document. It states where chartta is going and the rules that
decide between designs. It carries no history.

## Vision

An offline-first topographic map and trip planner for trekking in Finland.
You plan a multi-day route at the kitchen table, load the map sheets for
the area, and the phone then works in the backcountry exactly as it did at
home: no signal, no degraded mode, no surprises.

## Who it is for

- First: a class of wilderness guide trainees planning multi-day hikes.
  They know maps, they plan on paper today, and they walk the plan.
- Then: anyone trekking in Finland who wants the official topographic map
  and a plan on one screen.

The user is competent and outdoors. Cold hands, gloves, sun glare, rain on
the screen, a battery that must last days.

## What it is not

- Not a fitness tracker, a social feed, or a route marketplace.
- Not a turn-by-turn navigator. It shows where you are on a map you can
  read; it does not talk.
- Not global. Finland first, with the data quality that focus buys.
  Norway, Sweden and Switzerland follow, each only when its data is as good.
- Not free, and not ad-funded. No analytics beyond crash reports, no data
  harvesting, no account required to use the map.

## Later

Decided direction, not current work:

- The map comes from a data pipeline of our own that turns official
  topographic data into what the app consumes. Finland's starts from the
  National Land Survey's raster map and grows into our own vector tiles
  from its topographic database. Each new region is a new source in that
  pipeline: Norway and Sweden, then Switzerland.
- Cycling, once trekking is solid. Its defining feature is route planning
  on algorithms of our own; details when we get there.

## Business shape

Paid, cheap, and sustainable at pennies of profit per user. Order of
magnitude: one or two euros a month, or a one-time lifetime price around a
hundred euros. The numbers are placeholders; the constraint they encode is
real: per-user costs must stay near zero, so map data comes from open or
flat-rate sources and the app runs without a server wherever possible.

The code is free software under the AGPL. That is a fact about the code,
not a selling point: the audience is trekkers, and the app is sold and
described as a map, never as a free-software project.

## Principles

These settle design arguments. When two designs both satisfy the vision,
the one that honors more of these wins.

1. **Offline first.** Every feature works without a network. Network use is
   an explicit action the user takes (download an area, share a plan),
   never something the map does on its own while in use.
2. **One feature, one purpose.** A feature does one thing. A use case is
   either supported, completely, or not at all. No half-features, no
   "advanced mode".
3. **Muscle memory.** Controls stay where they are. The same action is in
   the same place with the same label every time. See [DESIGN.md](DESIGN.md).
4. **Gestures mean one thing.** A pinch zooms. It never also rotates. In
   each mode, every gesture maps to exactly one effect, and the mode
   shows on a key: while the map follows the position (`CTR` boxed), a
   swipe turns it rather than pans it. Every effect has a visible control
   too.
5. **The map is the product.** UI chrome is monochrome and stays out of the
   way; the map carries the color and the information.
6. **Finland's official map.** The National Land Survey's topographic map
   is what Finnish trekkers already read. Show that, not a generic
   world-map style.
7. **Honest about data.** Show the map's date and source. Never render
   stale or missing data as if it were current.
8. **Cheap to run.** Prefer designs with no server. When a server is
   unavoidable, it must be stateless or trivially small.
