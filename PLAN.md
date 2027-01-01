# Plan: chartta in Haskell

Build chartta again in Haskell on katdroid, one visible piece at a time,
beside the Flutter app until it can take its place. The first milestone is a
trial on the Pixel, because the main unknown is whether the map draws fast
enough.

The project ends with one app. If everything works, the Flutter app is
dropped. If the Haskell app is too slow, it is dropped instead.

It was fast enough, and the Flutter app was dropped on 2027-01-01. What is
below was written while that was "today's app". The last steps are in
milestone 7.

## Context

chartta is a Flutter app: 10,893 lines of Dart and 5,567 lines of tests. Of
the app, 6,061 lines import neither Flutter, MapLibre nor a phone plugin.
They are functions over data, and carry over to Haskell almost as they are.

katdroid can now build what chartta needs: SQLite, GPS in a foreground
service, a MapLibre map, and saved edits running on the phone in about a
second.

What wasn't known was the map's speed. On a tiny map, MapLibre's Android
library took 12 to 16 ms per frame at the median, and the Pixel allows 16.7
ms. Milestone 1 has since shown that it is fast enough.

## Goals

- chartta does what the Flutter app does, following DESIGN.md, with all its
  logic in Haskell.
- It opens the store that the Flutter app wrote, and loses nothing in it.
- The map moves at least as smoothly as it does today.
- A saved edit shows on the phone within about two seconds.

## Non-goals

- Making katdroid usable by others, Haskellers or not, with a clean line
  between its base and the Haskell layer on it. That is a project of its
  own, if the Haskell app is kept.
- New features or a new design along the way.
- Rewriting `pipeline/` (Dart) or `chart/` (JavaScript). The app shares only
  file formats and an HTTP interface with them.
- Vector tiles made from MML's data, iOS, and publishing on Google Play.

## Design

**A pure core with a thin Android edge.** The core is `step :: State ->
Event -> (State, [Effect])`, with a second function from the state to what
is on the screen. State that `main.dart` keeps in its widget today moves
into the core. The edge turns Android's calls into events and performs
effects.

**The core is tested on the desktop.** It has a cabal file and a tasty
suite, and ghcid runs both without a phone. The Dart tests are ported with
each piece, as its specification. The Flutter app's corpus of stores is
read as it is.

**Soft keys and windows are a drawing that Haskell computes.** It is a list
of texts, lines and shapes with positions. One small Java view plays it back
and passes touches to Haskell, which finds the key or lets the map have the
touch. The labels are in a fixed-width font, so Haskell can lay them out and
test them without Android. Only the text prompt needs a real Android text
field, for its keyboard.

**Everything tied to a place on Earth is a layer of the map.** That covers
waypoints, their labels, route lines, chevrons and the phone's position. In
katdroid's trial, Android views came off the map in one of two fast swipes.
chartta's symbols and inverse-video labels go in as images made from the
same shapes as the keys.

**Downloads use Haskell's own HTTP client.** The same code can then be run
on the desktop against the local chart service. Whether it finds Android's TLS certificates is untried. The
fallback is Android's client.

**Code goes in `haskell/`, beside the Flutter app's `app/`.** It takes the
name `app/` once that is deleted.

## Milestones

Each ends in something to see on the phone. Phone checks are gathered into
one run per milestone.

### 1. The map is fast enough (passed 2026-12-31)

A throwaway trial, made from katdroid's map app.

1. It draws the Pallas area over the world overview, once from OpenStreetMap
   vector sheets and once from MML's raster, in chartta's style. A route of
   twenty waypoints is on it with chartta's own symbols, and the position
   changes every second.
2. The trial and today's app make the same moves on the Pixel: a slow drag,
   fast swipes, and a pinch through the zoom levels. Frame times are
   compared.

**Passes if** both maps are at least as smooth as today's app. The target is
95% of frames within 16.7 ms.

**If it fails,** tune the style and the way MapLibre draws first. After that
comes MapLibre's C API, which today's app is built on. That is another
choice of map library, for the author to make.

**It passed.** Three runs of ten moves in each app, on the Pixel 6a:

| Map | App | Frames on time | Refreshes missed | Longest frame |
|---|---|---|---|---|
| OpenStreetMap | today's | 99.2% | 0.8% | 34 ms |
| OpenStreetMap | Haskell | 99.5% | 0.6% | 50 ms |
| MML | today's | 99.1% | 1.4% | 150 ms |
| MML | Haskell | 99.8% | 0.2% | 33 ms |

Differences this small may be chance. In single moves, either app was ahead
by a few frames. Drags and pinches took the map equally far in both. Fast
swipes took it about 40% further in the Haskell app, so it had more to draw.
None of its late frames had a garbage collection in it.

The Haskell app did its own panning, pinching and gliding. MapLibre's
Android library ignores a pinch slower than a set speed, and it ignored the
trial's.

The trial doesn't show:

- how it feels under a real finger;
- the map while sheets download, or with soft keys and windows over it;
- long use, with a warm phone, or how much battery it takes;
- other places, long routes or other phones.

The trial is on the branch `map-trial`, in `trial/`.

### 2. chartta opens (passed 2026-12-31)

1. katdroid lets an app set its signing key and version.
2. `haskell/` has the core, its tests and the ghcid loop, and builds an APK
   that installs beside the Flutter app.
3. The map draws the sheets already on the phone, takes only chartta's
   gestures, and reopens where it was left. Haskell does the gestures, as in
   the trial, and a swipe glides as far as in today's app.
4. The soft keys work for the map itself: N-UP, ZOOM, and SHOW with GRID,
   BRIGHT and HUE. They stay clear of Android's bars.
5. The map credit shows in the advisory strip, and UTIL opens the LICENSE
   page.
6. The trial's moves are repeated with the soft keys on the screen, and the
   map is still as smooth.

Demo: open it, move the map, turn the hue, then change a label in the code
and see it change on the phone.

Repeated on the Pixel, three runs of each, frames on time:

| | OpenStreetMap | MML |
|---|---|---|
| this app | 99.8% | 100.0% |
| the trial | 99.8% | 99.9% |
| the Flutter app | 99.4% | 99.2% |

After a finger moves, the first frame comes in 64 and 58 ms, against 56 and 59
in the Flutter app and 39 in the trial; why isn't known. The Flutter app
had a route of 17 points on the map and this one had none, how far this one's
map went wasn't logged, and the author's chartta ran in the background. A
changed label was on the phone 1.3 to 2 s after it was saved, with the
workstation busy.

### 3. It knows where you are (passed 2026-12-31, the walk skipped)

1. The phone's position is on the map, with its accuracy and age, and the
   crosshairs keep the map on it.
2. Tracking goes on with the screen off.
3. The position window and the location advisories show, with location off,
   refused or lost.

It takes one source of positions at a time. katdroid's GPS app listens to
all of them, and a rough network position between GPS ones could count as
reaching a waypoint.

Demo: a walk with the phone in a pocket. The author chose to skip it, as no
fault was suspected and everyday use would show one.

### 4. The map comes by itself (passed 2026-12-31, but for airplane mode)

1. Sheets are fetched as the map is zoomed in, resumed after a lost
   connection, and checked against their hash: every map first, then the
   contours, the finest first, then the elevations.
   They go where the Flutter app keeps them, in `files/maps` of the app's
   internal storage, so that milestone 7's update finds them. External
   storage, where adb can put sheets meanwhile, is then read only on a phone
   that has been given no service.
2. Progress, the download advisories and DELETE MAPS work.
3. The OpenStreetMap map has its contours, always on. The Flutter app got
   them after this plan was written. Drawing them comes already with
   milestone 2.

The phone check uses the chart service on the workstation, as
chart.chartta.fi isn't deployed.

Demo: delete the maps, zoom in on Pallas, and turn airplane mode on and off
halfway.

### 5. Points (passed 2026-12-31)

1. Waypoints show on the map, and a tap reviews one.
2. ADD, EDIT and DEL work, with the text prompts and the box that selects
   many.
3. PT MENU lists them, with elevations from the elevation sheets.

Demo: plan a day's stops by hand.

### 6. Routes (passed 2026-12-31, the walk skipped)

1. ADD, DRAW, DEL, DIR and REVERSE edit the current route, drawn with its
   chevrons.
2. RT MENU shows the routes, with the preview map.
3. Navigation works along the route: next waypoint, magnetic heading,
   closing speed and time left.

Demo: draw a route and walk its first legs. The walk was skipped, as in
milestone 3.

### 7. It replaces the Flutter app

1. The Haskell app installs as an update over the Flutter one, and the
   points, routes and settings are still there. It is rehearsed first, on a
   copy of the data in an app of another name. Done 2026-12-31, on the
   author's phone.
2. How the phone is given its service and key without adb is settled.
3. The author uses it for real for a while, and what turns up is fixed.
4. The Flutter app is deleted, and README.md and ARCHITECTURE.md describe
   the Haskell one. Done 2027-01-01, ahead of 2 and 3 as the author chose,
   after the two were compared feature by feature and nothing was missing.

Demo: the update, on the author's phone.

## Cross-cutting

- **The Flutter app meanwhile.** Milestone 1 has passed, so it gets only
  fixes from now on, and no feature is built twice.
- **Signing.** Android accepts the update only if it is signed with the
  installed app's key. The Flutter app's build file uses the debug key of
  the machine that built it, so the first update is signed there, with that
  key. `apksigner` can hand over from it to one of chartta's own later,
  which is untried. The author makes and keeps that key, and settles its
  backup first, and what to do if the handover fails, such as an export of
  the data. Until the update the Haskell app goes by a
  name of its own (application ID), and leaves the Flutter app alone.
- **Saved state.** ARCHITECTURE.md's rule stays: any build reads any other
  build's store and never damages what it doesn't understand. Until
  milestone 7 the two apps have separate stores, and the Flutter app's can
  be copied across for testing.
- **Map credit.** The two minutes that the credit shows today are more than
  the five seconds that [OpenStreetMap's
  guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)
  ask for, as long as the license stays easy to find. The LICENSE page also
  needs ESA WorldCover (CC BY 4.0), the source of the OpenStreetMap map's
  land cover. Today's app lacks it too.
- **Reloading code.** Threads must end before new code from ghcid takes
  over. A download then resumes from its partial file.
- **Speed while developing.** Interpreted Haskell was about 9 times slower
  than compiled in one test. If redrawing the keys lags, that part moves to
  a compiled package.
- **Screen readers.** Keys drawn in one view are invisible to TalkBack
  unless described to it. Flutter does some of this by itself, and this plan
  doesn't.

## Alternatives

- **Port the whole core first, then the screens.** The core would be quick
  to test, but nothing would be on the phone for a long time, and the map's
  speed would be learned last.
- **Android's own buttons and text views for the keys.** They bring screen
  reader support, but every one is several calls from Haskell to Java, and
  the layout can only be checked on a phone.
- **Kotlin and Compose for the screens.** Well trodden, but the logic of the
  display would be split between two languages, and Compose code is outside
  the fast loop.
- **Keep Flutter's screens over a Haskell core.** The least work, but it
  keeps both toolchains and two kinds of reload.
