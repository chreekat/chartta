# Chartta: design language

A living document. It describes how the app looks and behaves to the hand
and eye, and why. [VISION.md](VISION.md) holds the principles this
language serves.

## The model: a tactical situation display

The inspiration is the AH-64D's Tactical Situation Display: a map in the
middle of a multi-function display, surrounded by a bezel of buttons whose
text labels sit at the screen edge next to each button. A label is boxed
when its option is active. Switching the display's page or phase swaps the
set of labels; the ones that survive the switch keep their position.

Chartta borrows four things from it:

1. **Text soft keys on the edges.** Short text labels along the screen
   edges, not icons. Text is unambiguous and can be read without learning a
   symbol set. Labels are uppercase, fixed-width, and abbreviated the same
   way everywhere (`N-UP`, `TRK-UP`, `PLAN`, `AREAS`).
2. **A box means active.** An option that is on, or the page you are on,
   draws a box around its label. A key whose action is running draws its
   label in inverse video for as long as the action runs, the touch of a
   finger included. Unavailable options are dimmed but stay in place; they
   never disappear, so the layout does not shift. A key that opens another
   page carries an arrow above its label, and its box, when active,
   encloses arrow and label.
3. **Modes change the keys, not the map.** The current mode decides which
   soft keys exist. The map underneath stays, with the same pan and zoom
   gestures in every mode.
4. **Fixed positions.** Within a mode a key never moves. Across modes a key
   that exists in both keeps its position. New positions open for new
   keys; old positions do not get reused for different functions.

Everything the soft keys do is also available to touch where touch is the
natural tool: panning the map by dragging, zooming by pinching, selecting
a thing on the map by tapping it.

## Screen layout (phone, portrait)

    +----------------------------------+
    | status: coords   scale   heading |   one status row, read-only
    |----+                        +----|
    | L1 |                        | R1 |
    | L2 |                        | R2 |
    | L3 |          map           | R3 |   left and right columns:
    | L4 |                        | R4 |   mode-specific soft keys
    | L5 |                        | R5 |
    | L6 |                        | R6 |
    |----+------------------------+----|
    | MAP  | PLAN  | TRIP  | AREAS | ..|   bottom row: modes (pages)
    +----------------------------------+

- The map fills the whole display. Status row, columns and mode row are
  drawn over its edges. Soft keys are bare text with no background, as
  on the TSD; only the status row sits on an opaque strip.
- The bottom row selects the mode. The current mode is boxed.
- Left and right columns hold the mode's options. A column key is a
  toggle (boxed when on), a momentary action, or a selector that opens a
  short vertical list in place of the column; the list closes on choice.
- The status row shows own position in the selected coordinate format,
  the map scale, and the heading or orientation. It never holds controls.
- Soft keys are at least 48 dp tall and reach the screen edge so that a
  gloved thumb can hit them without looking.

Landscape and tablet layouts put the columns on the long sides and the
mode row at the bottom. The positions stay fixed per layout.

## Gestures

Exactly these, in every mode:

| Gesture | Effect |
|---|---|
| one-finger drag | pan |
| pinch | zoom, about the pinch center, scale only |
| two-finger twist | turn the map, only while `N-UP` is off |
| tap | select what is under the finger, as the mode defines |

Orientation is a soft key: `N-UP` boxed holds north up and the twist does
nothing; `N-UP` unboxed frees the map to the twist, and pressing `N-UP`
turns it back north. No long press, no double tap, no two-finger tilt. A
gesture that is not in the table does nothing.

## Modes

The initial set. Each mode has one purpose.

- **MAP**: look at the map. Orientation, layers, coordinate format,
  centre-on-me.
- **PLAN**: build a route. Add, move and delete waypoints; see leg
  distance, ascent, and estimated time.
- **TRIP**: walk a plan. Current leg, distance to next waypoint, off-route
  indication, track recording on or off.
- **AREAS**: choose which map areas live on the phone. Download, update,
  delete; see sizes and map dates.

Settings that are not about the map in front of you (units, payment,
about, licenses) live behind one soft key in MAP, not in a mode of their
own.

## Visual

- UI chrome is monochrome: one foreground color on one background color,
  with a dim variant for unavailable keys. The map carries all other color.
  The foreground is the AH-64D MPD's symbology green on black; white
  vanished against the pale map, green does not.
- A high-contrast day scheme and a dim night scheme, switched explicitly.
- Fixed-width typeface for soft keys and the status row; the map's own
  labels are the map's.
- Text drawn over the map sits on a backdrop in the background color
  exactly the size of its glyphs, with no margin, as on the TSD; that is
  what makes it read over any map color without a strip behind it. A box
  hugs its label with a hair of margin and is filled the same way; only
  a box that encloses an arrow and a label is see-through between them.
- No animation beyond the press feedback. Nothing slides, fades, or
  bounces; a mode switch is instant.

## Words

The attribution the map license demands is shown in the status row's
corner, and in full behind the about key. The map's edition date is part
of what AREAS shows for each area.
