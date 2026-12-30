# Chartta: design language

A living document. It holds the principles every feature follows, the
ones no single piece of code can carry. What each feature does is in
the code and its tests. [VISION.md](VISION.md) holds the goals this
language serves.

## The model: a tactical situation display

The inspiration is the AH-64D's Tactical Situation Display: a map in the
middle of a multi-function display, surrounded by a bezel of buttons whose
text labels sit at the screen edge next to each button. The format of a
label says what its button does.

Where the TSD has a way of doing something, chartta takes it, scaled down
to walking, and says so ("as on the TSD"); it departs only on purpose.
The reference is the DCS AH-64D flight manual, cited by page.

Chartta borrows from it:

1. **Text soft keys on the edges.** Short text labels along the screen
   edge, not icons. Text is unambiguous and can be read without learning a
   symbol set. Labels are uppercase, fixed-width, and abbreviated the same
   way everywhere (`N-UP`, `ZOOM`). Symbols are few, and the TSD's own.
2. **A box means on.** A maintained key, one that toggles an option,
   draws a box around its label while the option is on.
3. **Inverse video means in progress.** A momentary key, one that
   commands an action, draws its label in inverse video for as long as
   the action runs.
4. **Fixed positions.** A key never moves: every slot sits in the same
   place on every page, on a lattice after the MPD's, and whatever sits
   on a key sits at its slot.
5. **An arrow means a sub-page.** A key that opens a sub-page carries a
   right-facing arrow above its label.

## Screen layout

The map fills the whole display; the soft keys are drawn over its
edges, bare text with no strip behind them, as on the TSD. The top row
sits low, just above the side columns, in reach of a thumb on a phone
held in one hand. A key's whole cell takes the touch, and it is at
least 56 dp tall.

Each window has a place of its own, kept whatever else shows, so none
moves when another opens and none stacks on another; an overlap is a
bug.

## Gestures

Each gesture has exactly one effect in each mode, and the mode shows on
a key. No long press, no double tap; a gesture with no effect in a mode
does nothing there.

## Bearings

Bearings are magnetic, as on the TSD: what a compass in hand reads. The
declination comes from the World Magnetic Model at the phone's position
and the date, with no network and no sensor. Bearings never use the
phone's own compass or heading, which are not trusted.

## Advisories

The EUFD strip across the top of the display says only what the display
does not otherwise say.

## Bad internet

The app is lenient and graceful with bad internet, which is the usual kind
where a chart is needed. A slow, broken or absent connection is an ordinary
condition, not an error: the app keeps working with what it has, never
throws away what already came, and carries on by itself when it can.

## Visual

- UI chrome is monochrome: one foreground color on one background color.
  The map carries all other color. The foreground is the AH-64D MPD's
  symbology green on black; white vanished against the pale map, green
  does not. The one exception is ownpos, in the TSD's ownship blue.
- The map is drawn dimmed, so thin green strokes read over it.
- Fixed-width typeface for chrome; the map's own labels are the map's.
- Text drawn over the map sits on a backdrop in the background color
  exactly the size of its glyphs, with no margin, as on the TSD; that is
  what makes it read over any map color without a strip behind it. A
  drawn symbol is hollow, as on the TSD: black only inside its outlines,
  the map around them.
- Things move only with the hand. The test for any motion is whether
  the hand drives it, not whether pixels change: what a finger drags
  follows it and what it flings carries on, while a key or a tap changes
  the display at once, with no transition between before and after.
  Feedback answering the hand passes too, such as a refused entry's
  shake; a menu growing out of its key, or a list scrolling itself after
  a paging press, does not.
