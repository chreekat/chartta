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
   way everywhere (`N-UP`, `ZOOM`). The only symbols are the paging
   arrows, the point menu's expand arrow, and the centering crosshairs.
2. **A box means on.** A maintained key, one that toggles an option,
   draws a box around its label while the option is on.
3. **Inverse video means in progress.** A momentary key, one that
   commands an action, draws its label in inverse video for as long as
   the action runs.
4. **Fixed positions.** A key never moves.
5. **An arrow means a sub-page.** A key that opens a sub-page carries a
   right-facing arrow above its label, exactly as wide as the label: a
   thin shaft with a small head. Its box, while the sub-page is
   open, encloses arrow and label. While a page of its own is open over
   that sub-page, the key stays boxed, drawn at partial intensity.

## Screen layout (phone, portrait)

The map fills the whole display. The soft keys are drawn over its edges:
a column of six slots on each side, filled top down and ending a little
above a row of four slots across the bottom, B1 to B4, bare text with no
strip behind them, as on the TSD. The TSD's top row, T1 to T4, sits just
above L1 and R1 rather than at the top of the display, in reach of a
thumb on a phone held in one hand. Like the MPD's buttons, every slot
sits in the same place on every page, on a lattice of lines after the
MPD's: the side columns' six a key's height apart, with 2.3 pitches
below the last, more than the MPD's 1.9, so the bottom row and the
windows above it keep clear of L6 and R6; the rows' four spread across the
display's width, as many pitches in from each side as on the MPD, so
their pitch follows the phone's width. Each slot is a pitch wide and
centered on its line, and a label sits on its line at its edge, running
past its slot if it must: overlap is fine where nothing on the page
competes. The bottom row's second and third labels sit beside their
lines on the outer side, the text's edge on the line, clear of the command heading centered between
them on the map page, as on the TSD; the third stays there on every
page, so ROUTE never moves. The fourth starts at its line too, its box
clear of the third's. The heading takes the taps that land on it. The top row's
texts sit at one height, a key without a page arrow keeping the arrow's
room empty, as on the TSD. A key is at least 56 dp tall, and its whole
cell takes the touch; a side key's cell is as wide as its label and a
margin, so all of a long label takes it, and the map beside a short one
keeps its taps. A sub-page's
status window, a boxed line of text, sits in the present position
window's place, which no sub-page with a status window shows, as the
TSD's review window sits just above its bottom row; or above the
keyboard while one is up. Each
window has a place of its own, kept whatever else shows, so none moves
when another opens.
Advisories show as the EUFD's do, in a black strip across the top of
the display, one line each, with `CLR` at the strip's right end, a thin
`<` before it marking it as a key, since no display edge does; see
Advisories.

## Soft keys

The right column, top down, on every sub-page but ROUTE:

- `N-UP`, maintained: holds north up.
- Crosshairs, a ring with a tick out from it on each side, at R2,
  maintained: the map follows the phone's position, centered on
  it at once and at each fix after, as the TSD's center mode keeps the
  map on the aircraft. While it does, gestures never move the map off
  the position: a pinch zooms about it, and a one-finger swipe turns the
  map about it while north is not held up, and does nothing while it
  is. Zoom and orientation stay as they were.
- `ZOOM`: the zoom selection menu, a bar that takes the right
  column's place while open, as wide as the route window and its
  scale's margins, boxed on three sides and open to the
  screen's edge, its title `ZOOM` written down its inner border, one
  letter under the other, breaking the line. A drag up in it zooms out, down
  zooms in, about the map's center. A tap in it closes it, as does
  changing page or sub-page. The map
  outside it works as usual.

The left column:

- `SHOW` at L1 on the main page and the SHOW and ROUTE sub-pages,
  maintained: the SHOW sub-page, for what the map shows.
- `POSITION` at L2 with no sub-page open, maintained: the present
  position window, centered just above the bottom row, under the status
  window, in the review window's rounded box. In the
  TSD's layout: datum and MGRS, then latitude and longitude and
  altitude; of those, only latitude and longitude are shown. At the end
  of the first line it gives the fix's accuracy, the radius the phone is
  likely within (`±12M`), and once the position is no longer current,
  how old the last fix is instead (`LAST 4 MIN`), the window faded like
  ownpos. While POSITION is on and the position current, a faint blue disc of
  that radius surrounds ownpos on the map. The window shows once the
  phone's position is known. Window and disc show on the main page and
  the SHOW sub-page, not on POINT's or ROUTE's.

The top row is empty on the map pages.

The SHOW sub-page's left column below SHOW, each key but BRIGHT and HUE
maintained, boxed while what it names shows:

- `BRIGHT` at L2, momentary: the brightness selection menu, drawn and
  closed like ZOOM's but over the left column, showing the map's
  brightness in percent between `HI` and `LO`. A drag up in it brightens
  the map, down dims it, the menu's height for the whole range, from 20%
  to full.
- `FRAME` at L3: the bezel, on at first: a short white tick where each
  key's line meets the display's edge, as the MPD's bezel marks its
  buttons, and a thin cyan frame around the keys' area, over every
  page.
- `GRID` at L4: the grid and its status window, on at first. The TSD
  keeps it at T5 of its MAP sub-page.
- `WAYPOINT DATA` at L5: the waypoint status window, off at first.
- `HUE` at L6, momentary: the hue selection menu, drawn and closed like
  BRIGHT's, showing the chrome's hue in degrees. A drag in it turns the
  hue of all the green the display draws, the menu's height for the
  whole wheel, its saturation and lightness kept: MPD green at first.

The bottom row selects a sub-page, as the TSD's does:

- `POINT` at B2, maintained: the POINT sub-page, for the points on the
  map, opening with the waypoint navigation heads to under review, or
  else the lowest-numbered waypoint.
- `ROUTE` at B3, maintained: the ROUTE sub-page, for the route.
- `RT MENU` at B4, on the ROUTE sub-page only: the route menu.
- `PT MENU` at B4, on the POINT sub-page only: the point menu.

The POINT sub-page's left column:

- `POINT>` at L1, a data entry key, the reviewed point's index under
  its name, as on the TSD: the prompt `POINT:` for a point to
  review, with the keyboard up, the key boxed while it is open. Enter
  reviews the waypoint the text names, by index in any case (`W03`,
  `w3`) or by number alone (`3`), and closes the prompt; text naming no
  waypoint changes nothing.
- `ADD` at L2, maintained: the ADD format, for adding a waypoint. Its status
  window shows the index the next waypoint gets: `W` and the lowest
  number no waypoint holds, `W01` first. A tap on the map drops the
  waypoint there, and the status window turns into the prompt
  `W01 TYPE:` for its type, dimmed a little, the types listed in a box
  of their own beside it, sharing its border and rising from its line,
  each a line a tap picks: `WAYPOINT`, `PARKING` (where the car is left), `START`,
  `BREAK` (a lunch, a break, a short stop), `NIGHT STOP` and `END`. A pick turns it into the prompt `W01 LABEL:`
  for its label, with the keyboard up: up to 8 characters, uppercase.
  Enter adds the waypoint and leaves ADD format; entered blank, the
  waypoint has no label. Leaving ADD format at either prompt keeps the
  waypoint, a plain `WAYPOINT` until a type is picked, without a label.
- `EDIT` at L3, maintained: the EDIT format, for changing a waypoint's
  type and label (the TSD's edits the label, coordinates and altitude,
  never the type). It keeps the review, and a tap on a waypoint reviews
  it there too. `TYPE>` takes L1, a data entry key with the reviewed
  point's type under its name, boxed while its prompts are open: a
  press asks for the reviewed point's type, as ADD's prompt does, then
  its label, the field holding the label it has; Enter changes it and
  leaves EDIT format on, the point reviewed. With no point reviewed it
  does nothing. No other left key shows but `EDIT`, boxed.
- `DEL` at L4, momentary: the DEL format, for deleting the reviewed
  waypoint, whether or not one is under review yet; a tap on a waypoint
  reviews it there too. A selection menu titled `DEL` takes the places
  of L3 and L4, attached to the left edge: `YES` deletes the reviewed
  waypoint and leaves DEL format, doing nothing while none is reviewed;
  `NO` leaves DEL format, the review kept. The only other left key is
  `MULTIPLE` at L5, maintained, which the TSD lacks: while it is on, a
  one-finger drag on the map draws a box from where it starts to where it
  ends instead of moving the map, selecting the waypoints inside as it
  goes, their labels inverse, in place of those selected before. A
  pinch still zooms; a tap does nothing. `YES` then deletes every
  selected waypoint, doing nothing while none is. Turning `MULTIPLE` on
  ends the review; turning it off drops the selection.

On the POINT sub-page outside ADD format, a tap on a waypoint's symbol or
label reviews it: its label turns inverse, and the status window shows
it in the TSD's review layout, three lines in fixed columns:

    W01 BREAK      LUNCH    ETE 02:15 ETA 14:05
                                 347°M   9.0 KM
    N68 10.39 E024 5.53

index, type, where the TSD has its identifier, and label; the planned
ETE, `HH:MM` as the waypoint status window's, and the ETA, the clock
time it leads to; magnetic bearing (marked `M`) and distance from the
phone's position; latitude and longitude in degrees and minutes. All
but the index, type, label and coordinates are blank until a fix
arrives. The planned times are at 4 km/h over the distance, never the
measured closing speed. The TSD's identification, datum, MGRS, altitude
(to be in meters) and NM columns stay blank. Another tap on the reviewed waypoint
ends the review, as do a tap clear of every waypoint, ADD, and closing
the sub-page. The review sits above the map, not on it: its box fits
its text, centered, with rounded corners.

There are twelve routes, `A` to `L`, each waypoints in the order they are
to be walked; one at a time is current, `A` at first. The current route
is the one navigation follows and the ROUTE sub-page edits, drawn on the
map as a straight green line from each point to the next, on every
sub-page, with an open chevron halfway along each leg, as wide as the
line, pointing the way the route runs, at full intensity, or partial
under a direct route. The other routes are not drawn on the map, as on
the TSD; the route menu's preview shows a route once it is current. (Paths, which follow trails and streets, are another thing,
not built.) Deleting a waypoint takes it out of every route too.

Navigation heads to the route's next point, starting at its first, or
to a direct route's point (see `DIR`).
Passing it moves on to the point after, as the TSD sequences a
route, scaled down to walking: reaching a threshold through it within
100 m of it, from the side the way in comes from, or coming within 20 m
of it from beyond the threshold, rejoining the route; at a point with
none after it (the route's last, or a direct route's point off the
route), within 20 m from any side. The threshold is square to the way in on the outside
of a turn and bisects the turn on its inside; without a turn it is
square to the way in on both sides. Where no route point comes before
it (the first, or a direct route's point), the way in starts at the
phone's first position after it was set; until then, nothing passes it. Editing
the route keeps navigation on the same point; a point put in its place
comes next, and if it leaves the route, the one after it does. In the bottom
row's middle gap, between B2 and B3, the command heading shows the
magnetic bearing from the phone to that point in three digits, a little
larger than the keys' labels, in a rounded box whose border rests on
the labels' baseline, as on the TSD, whenever both are known.

With no sub-page open, or SHOW's, and `WAYPOINT DATA` on, the waypoint
status window sits just inside B1's slot, above the present position
window's place, its lower edge tucked
behind it, and stays there whether POSITION is on or off, as on the TSD; in a
rounded box like the review window's:
the index of the point navigation heads to, then its distance from the
phone in kilometers (`W01  9.1 KM`), under 200 m in whole meters
(`W01  85 M`), the number larger than the rest.
The distance shows once the phone's position is known. Below it, as on
the TSD, the ETE, in the larger digits: `HH:MM` from five minutes on,
`M:SS` under. It comes from the closing speed, how fast the
straight-line distance to the point has shrunk over the last five
minutes (a line fitted through the distances at each fix's time), so a
winding trail slows it as it should; it shows once that spans 15 s,
and not below 0.5 km/h or past ten hours; otherwise a lone `0`. A new
point starts the distances over, keeping the last closing speed until
they span 15 s. Without a point to head to, the window stays, blank but
for that `0`.

The ROUTE sub-page's right column is the route window, over R2 to R5: a
selection menu titled with the current route's name, attached to the
right edge, as wide as four characters and most of one either side, or
its longest label if longer, listing the
route's points by index from the bottom up, the first at R5, then `END`.
The reviewed point is boxed, and the point navigation heads to
underlined. `END` is disabled but in ADD format with a point under
review: a bar as tall as its
label, flush with the screen edge. A swipe in the window scrolls it a slot per
slot's height swiped, down toward the route's end, no further than its
ends. The route scroll arrows, short and hollow, sit at R1 (up, toward
`END`) and R6 (down, toward the first point). The window's pages start
every four entries; an arrow goes to the next or previous page's start
from wherever a swipe left the window, no further than its ends.

The ROUTE sub-page's left column:

- `ADD` at L2, maintained: the ADD format, for putting waypoints into the
  route. Entering it scrolls the window to show `END` when the last
  point was in view. A tap on a waypoint
  selects it for review, then a press on a window slot puts it there,
  the point in that place and those after it moving one later, and ends
  the review. ADD format lasts until ADD is pressed again or another
  format is entered.
- `DRAW` at L3, maintained: the DRAW format, for drawing the route out
  point by point. Its status window shows the index the next waypoint
  gets, as in the POINT sub-page's ADD format. A tap on a waypoint puts
  it on the route's end, unless it is already the last point; a tap clear of every waypoint drops a new one
  there, without a label, and puts that on the end. The route window
  keeps the end in view. DRAW format lasts until DRAW is pressed again
  or another format is entered. Entering it ends the review.
- `DEL` at L4, maintained: the DEL format, for taking points out of the
  route. A press on a window slot takes its point out; a tap on a
  waypoint on the map takes every visit to it out. DEL format lasts
  until DEL is pressed again or another format is entered.
- `DIR` at L5, momentary and maintained at once (p.169): for a direct
  route. Without one, a press enters the DIR format, the key in inverse
  video, and another press, or leaving the sub-page, leaves it. In DIR
  format a tap on any waypoint, or a press on a window slot, sets a
  direct route to its point and ends DIR format. Navigation then heads
  straight there: a full-intensity line from the phone to the point,
  the route line at partial intensity. While the direct route is set
  the key is boxed, and a press on it ends the direct route, navigation
  going on along the route. Passing the point ends it too; if the route
  visits it, it goes on from the point after.

Outside a format, a press on a window slot reviews its point, and a tap
on a waypoint reviews it, as on the POINT sub-page. For a point the
route still comes to, the review's distance and planned times run
along the route, through its points from the next one on, as on the
TSD; under a direct route, or for a point passed or off the route, they
are straight.

## Route menu (RTM)

`RT MENU` opens the route menu, a page of its own: the map gives way to the
display's background, and comes back as it was. Above the top row, in a
rounded frame across the display, the preview map shows the current
route, north up, as large as it fits with its points' symbols and
labels inside the frame; the frame stays empty while the route has no
points. The preview takes no gestures, and the crosshairs do not move it. Pressing `RT MENU` again
returns to the ROUTE sub-page; pressing `ROUTE` closes both, back to the main
page. The bottom row keeps `ROUTE` at B3,
boxed at partial intensity, and `RT MENU` boxed at B4; no other key of the
map shows.

The top row's keys, T1 to T4, are four routes' names at a time; the
current route has `CURRENT` under its name, as large, and its name
is boxed unless DELETE has chosen another. Below each name, in a tall
rounded box in that slot's column, are the route's numbers, left-justified,
each label over its value: `PTS` over how many points it has, a blank
line, and `KM` over its length along its straight lines, to a tenth, or
`M` over whole meters under 200 m; the numbers stop at 999 and 999.9.
A route without points leaves its box empty. A tap on the box does what
a press on the name does. A swipe across the routes scrolls them a slot per
slot's width swiped, left toward `L`, no further than the ends.

The routes come in pages of four, starting at `A`, `E` and `I`. The
MPD's paging arrows, hollow, sit at B1 (back) and B2 (forward), with
`PAGE` over the page and the count (`1/3`) between them in smaller
text: the page that starts at or before the first route shown. An arrow
goes to the previous or next page's start from wherever a swipe left
the routes, and does nothing past the first or last page.

- `NEW` and `DELETE`, a selection menu titled `RTE` over L4 and L5,
  attached to the left edge, one of them boxed, `NEW` at first: what a
  press on a route's name does. Under `NEW` it makes the route current,
  navigation starting at its first point, a direct route kept. Under
  `DELETE` it chooses the route, boxing its name, and the menu turns to
  `YES` and `NO` in the same places, titled `DEL` as POINT's are: `YES` empties the route, its name
  staying, and `NO` keeps it. Either brings back `NEW` and `DELETE`,
  `NEW` boxed.
- `REVERSE ROUTE` at R5, momentary: turns the current route around,
  navigation heading on to the same point.

## Point menu (PT MENU)

`PT MENU` opens the point menu, a page of its own as the route menu is,
listing the waypoints; the TSD's COORD sub-page, without its acquisition
sources, search or other databases. Pressing `PT MENU` again returns to the
POINT sub-page; pressing `POINT` closes both, back to the main page. The
bottom row keeps `POINT` at B2, boxed at partial intensity, and `PT MENU`
boxed at B4; no other key of the map shows.

The waypoints are listed in index order, six at a time, one on each side
key's line, L1 to L6, a line each in fixed columns:

    W01 BR LUNCHBOX N68 10.39 E024 5.53

index, type as a two-letter code (`WP`, `PK`, `ST`, `BR`, `NS`, `EN`), label, and
latitude and longitude. At the right edge of each row is its expand key,
the TSD's short hollow arrow pointing left: a press expands the row into
the point review's three lines, in its rounded box, centered on the row's
line, and boxes the key; another press collapses it. One row at a time is
expanded. A tap on a row off its expand key, the TSD's acquisition,
returns to the POINT sub-page with its waypoint under review and the map
centered on it, the crosshairs off. A swipe up the list scrolls it a row per key's height swiped,
toward the last waypoint, a swipe down back toward the first.

The waypoints come in pages of six. The paging arrows sit at T1 (back)
and T2 (forward), with `PAGE` and the count (`1/6`) between them in
smaller text: the page that starts at or before the first waypoint shown.
An arrow goes to the previous or next page's start from wherever a swipe
left the list, and neither goes past the last page's start.

## Gestures

Exactly these:

| Gesture | Effect |
|---|---|
| one-finger drag | pan; under the crosshairs, turn the map about the position while `N-UP` is off, nothing while it is on; in the POINT sub-page's DEL format with `MULTIPLE` on, box the waypoints to delete |
| pinch | zoom, about the pinch center, scale only; under the crosshairs, about the position |
| two-finger twist | turn the map, only while `N-UP` is off; nothing under the crosshairs |
| tap | in the POINT sub-page's ADD format before its label prompt, drop a waypoint where it touched; elsewhere on the POINT sub-page but under `MULTIPLE`, and on the ROUTE sub-page outside DEL, DIR and DRAW formats, review the waypoint it touched; in the ROUTE sub-page's DRAW format, put the waypoint it touched, or else a new one where it touched, on the route's end; in its DEL format, take the waypoint it touched out of the route; in its DIR format, set a direct route to it |

Orientation is a soft key: `N-UP` boxed holds north up and the twist does
nothing; `N-UP` unboxed frees the map to the twist, and pressing `N-UP`
turns it back north. No long press, no double tap, no two-finger
tilt. A gesture that is not in the table does nothing.

## Advisories

The EUFD strip shows what the display does not otherwise say:

- `LOCATION OFF`: the phone's location is off.
- `LOCATION REFUSED`: chartta may not read it.
- `NO GPS FIX`: the fix is lost. Fixes come each second while chartta
  is open, standing still too; after 10 s without one, chartta asks the
  phone for a fix outright, and only if none comes is the fix lost. Any
  fix ends it.

`CLR` clears those showing. A cleared advisory stays cleared while it is
in force, and shows again if it clears up and later returns. Tracking
starts again by itself once location comes back on, or when chartta
returns to the foreground with the permission granted.

Tracking goes on while chartta runs, with the screen off or another app
in front, under an ongoing notification, `Tracking your position`;
chartta asks to show notifications once location is granted, and tracks
either way. There is no turning it off yet.

## Bearings

Bearings are magnetic, as on the TSD: what a compass in hand reads. The
declination comes from the World Magnetic Model at the phone's position
and the date, with no network and no sensor; in Lapland it is around
13° east, enough to miss a point by hundreds of meters over a few
kilometers if a true bearing were walked on a compass. Bearings never
use the phone's own compass or heading, which are not trusted.

## Visual

- UI chrome is monochrome: one foreground color on one background color.
  The map carries all other color. The foreground is the AH-64D MPD's
  symbology green on black; white vanished against the pale map, green
  does not.
- The map is drawn dimmed, its brightest white at 70% to start, so thin
  green strokes read over it; `BRIGHT` changes it.
- Fixed-width typeface for soft keys; the map's own labels are the map's.
- Text drawn over the map sits on a backdrop in the background color
  exactly the size of its glyphs, with no margin, as on the TSD; that is
  what makes it read over any map color without a strip behind it. A box
  hugs its label with a hair of margin; boxing leaves the backdrop as it
  is, and the map shows between backdrop and box. A drawn symbol, a
  pictogram, arrow or the crosshairs, is hollow, as on the TSD: black
  only inside its outlines, the map around them.
- A plain waypoint is a small, bold green ring around black, about half
  ownpos's width; the other types are line pictograms, twice
  that size: the European parking sign, a bold P in a rounded square, for `PARKING`, a short hollow arrow out of a ring for
  `START`, a cup for `BREAK`, a tent for `NIGHT STOP`, and the arrow into
  a ring for `END`. Each sits at its position with its label left of
  it, or its number when it has none, two digits without the `W` (`01`),
  as the TSD writes a point, each on the background color like the soft
  keys.
- The phone's position, ownpos, is a bold ring around black with a dot
  at its exact center, and small antlers on top, in the TSD's ownship
  blue, following the phone while the app is open; the one piece of
  chrome not in green. While the fix is lost, or location is off or
  refused, it is drawn hollow and faded at the last one.
- The status window casts a soft drop shadow, lifting it off the map;
  the command heading and grid status do not.
- A grid fixed to the display, not the map, divides it into squares,
  three across its narrow side, with lines crossing at its center: thin,
  translucent dark lines, as on the TSD. The grid status at the top row's
  right end, as on the TSD, gives a square's side at the current zoom (`3.7KM`, or `850M` under a
  kilometer), in a rounded box, its text a little smaller than the
  labels and its line level with their baseline, as on the TSD.
- No animation but one: the route window's points, the route menu's
  routes, and the point menu's waypoints slide fast, in 80 ms, into their
  places when a swipe scrolls them; a key or a tap that scrolls them
  jumps. Nothing else
  slides, fades, or bounces; the map jumps to where a key sends it.
