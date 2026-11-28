# Chartta: design language

A living document. It describes how the app looks and behaves to the hand
and eye, and why. [VISION.md](VISION.md) holds the principles this
language serves.

## The model: a tactical situation display

The inspiration is the AH-64D's Tactical Situation Display: a map in the
middle of a multi-function display, surrounded by a bezel of buttons whose
text labels sit at the screen edge next to each button. The format of a
label says what its button does.

Chartta borrows from it:

1. **Text soft keys on the edges.** Short text labels along the screen
   edge, not icons. Text is unambiguous and can be read without learning a
   symbol set. Labels are uppercase, fixed-width, and abbreviated the same
   way everywhere (`N-UP`, `CTR`).
2. **A box means on.** A maintained key, one that toggles an option,
   draws a box around its label while the option is on.
3. **Inverse video means in progress.** A momentary key, one that
   commands an action, draws its label in inverse video for as long as
   the action runs. A key under the finger is inverse too.
4. **Fixed positions.** A key never moves.
5. **A multi-state key shows its option.** A key that picks one of a few
   options shows the current one boxed below its label. Pressing it
   opens the options in its place and the places below, the current one
   boxed; choosing one closes the list, and choosing the current one
   changes nothing.

## Screen layout (phone, portrait)

The map fills the whole display. The soft keys are drawn over its edges:
a column on each side and a row along the bottom ending at the bottom
right corner, bare text with no strip behind them, as on the TSD. A key
is at least 56 dp tall, and its whole cell takes the touch. A sub-page's
status window, a boxed line of text, sits just above the bottom row.

## Soft keys

The right column, top down, on every sub-page:

- `N-UP`, maintained: holds north up.
- `CTR`, momentary: centers the map on the phone's position. Zoom and
  orientation stay as they were.

The bottom row selects a sub-page, as the TSD's does:

- `POINT`, maintained: the POINT sub-page, for the points on the map.

The POINT sub-page's left column:

- `ADD`, maintained: the ADD format, for adding a waypoint. Its status
  window shows the ident the next waypoint gets: `W` and the lowest
  number no waypoint holds, `W01` first. The `INPUT` gesture drops the
  waypoint, and the status window turns into the prompt
  `W01 FREE:` for its free text, with the keyboard up: up to 8
  characters, uppercase. Enter adds the waypoint and leaves ADD format;
  entered blank, the waypoint has no free text. Leaving ADD format at
  the prompt keeps the waypoint without free text.
- `INPUT`, multi-state, below `ADD` outside ADD format: how ADD
  format drops a waypoint, `TAP`, `HOLD` or `XHAIR`. A prototype, to
  compare the three on the phone. With `XHAIR`, ADD format draws a
  crosshair at the map's center, green arms outlined in black and open
  in the middle, and puts `DROP` below `ADD`.
- `DROP`, momentary, in ADD format with `INPUT` on `XHAIR`: drops the
  waypoint at the crosshair.

## Gestures

Exactly these:

| Gesture | Effect |
|---|---|
| one-finger drag | pan |
| pinch | zoom, about the pinch center, scale only |
| double tap, then drag the second touch | zoom about where it went down: drag down to zoom in, up to zoom out |
| two-finger twist | turn the map, only while `N-UP` is off |
| tap | drop a waypoint where it touched, only in ADD format with `INPUT` on `TAP`, before the free text prompt |
| long press | drop a waypoint where it touched, only in ADD format with `INPUT` on `HOLD`, before the free text prompt |

Orientation is a soft key: `N-UP` boxed holds north up and the twist does
nothing; `N-UP` unboxed frees the map to the twist, and pressing `N-UP`
turns it back north. No plain double tap, no two-finger tilt. A gesture that is not in the table does nothing.

## Visual

- UI chrome is monochrome: one foreground color on one background color.
  The map carries all other color. The foreground is the AH-64D MPD's
  symbology green on black; white vanished against the pale map, green
  does not.
- Fixed-width typeface for soft keys; the map's own labels are the map's.
- Text drawn over the map sits on a backdrop in the background color
  exactly the size of its glyphs, with no margin, as on the TSD; that is
  what makes it read over any map color without a strip behind it. A box
  hugs its label with a hair of margin and is filled the same way.
- A waypoint is a green ring at its position with its free text beside
  it, or its ident when it has none, each on the background color like
  the soft keys.
- No animation. Nothing slides, fades, or bounces; the map jumps to where
  a key sends it.
