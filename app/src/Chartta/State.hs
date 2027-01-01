{-# LANGUAGE StrictData #-}

-- | All that the app is at one time, what happens to it, and what of it is to
-- be seen.
module Chartta.State
    ( State (..)
    , Hand (..)
    , Event (..)
    , Effect (..)
    , started
    , step
    , screen
    , moving
    , sight
    , whereabouts
    , pointMarks
    , routeCourse
    )
where

import Control.Monad (join)
import Data.Aeson (Value)
import Data.Foldable (fold)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Advisories (Advisory, advisories, advisoryText)
import Chartta.Archive (Kind)
import Chartta.Arrival (arrive)
import Chartta.Camera
    ( Camera (..)
    , Place
    , Point (..)
    , Size (..)
    , beginning
    , centerOn
    , faceNorth
    , metersPerDp
    , onDisplay
    , pan
    , placeAt
    , within
    , zoomBy
    )
import Chartta.Clock (Clock)
import Chartta.Closing (Ahead (..), Closing (..), closer, closingSpeed, notClosing, timeLeft)
import Chartta.Course (Course, course)
import Chartta.Declination (magneticBearing)
import Chartta.Documents
    ( Changes (..)
    , Document
    , edited
    , editsOf
    , pointDocument
    , pointFrom
    , routeDocuments
    , routesFrom
    , unchanged
    )
import Chartta.Downloads
    ( Coming (..)
    , Downloads (..)
    , Need (..)
    , Needed
    , Piece (..)
    , askAnew
    , comes
    , ended
    , learned
    , mapPercent
    , neededBy
    , noDownloads
    , trouble
    , want
    )
import Chartta.Drawing (Rect (..))
import Chartta.Elevation (tileAt)
import Chartta.Fetch (Failure)
import Chartta.Geo (distanceKm, headingText)
import Chartta.Hand
    ( Change (..)
    , Glide (..)
    , Hold
    , Latch (..)
    , Touch (..)
    , drag
    , glideOf
    , glideOn
    , grab
    , latchOn
    , reach
    , speedOf
    , wheel
    )
import Chartta.Look (adjustBrightness, adjustHue, chromeInk, gridSquare, gridStatus, initialBrightness, initialHue)
import Chartta.Marks (Mark (..), marks, pick, reachOf)
import Chartta.Mode
    ( Action (..)
    , Centering (..)
    , MapPage (..)
    , Menu (..)
    , Mode (..)
    , Orientation (..)
    , mapOf
    , onPointPage
    , onRoutePage
    , pointPageIn
    , press
    , routePageIn
    , showsAhead
    , showsPosition
    )
import Chartta.PointMenu (listing, nextPage, pageBefore)
import Chartta.PointMenu qualified as PointMenu
import Chartta.PointPage
    ( Adding (..)
    , Format (..)
    , PointAction (..)
    , PointPage (..)
    , Tap (..)
    , boxed
    , entered
    , highlighted
    , keepReviewing
    , placed
    , promptOf
    , review
    , reviewed
    , shown
    , tapFor
    )
import Chartta.Points (Points, Waypoint (..), indexText, nextIndex)
import Chartta.Preview (fitted)
import Chartta.Review (nextLines, reviewLines, routeLines)
import Chartta.RouteMenu (Picking (Emptying), RoutesAction (..), band)
import Chartta.RouteMenu qualified as RouteMenu
import Chartta.RoutePage (RouteAction (..), RoutePage (..))
import Chartta.RoutePage qualified as RoutePage
import Chartta.Routes (Plan (..), Routes (..), destination, setOut, theRoute, unplanned, via, withPoints)
import Chartta.Settings (Settings, offLimitsOf, settingsChanged, settingsDoc, startingPage, valueOr)
import Chartta.Settings qualified as Settings
import Chartta.Sheets (Held (..), Part, Sheet (..), creditsOf, grids)
import Chartta.Shell
    ( Screen (Screen)
    , Target (..)
    , columnSlots
    , keyHeight
    , previewWindow
    , rowPitch
    , scrollEnd
    , targetAt
    )
import Chartta.Shell qualified as Shell
import Chartta.Style (Whereabouts (..))
import Chartta.Tiles (Tile (..))
import Chartta.Tracking
    ( Fix (..)
    , Freshness (..)
    , Report (..)
    , Tracking (..)
    , Trouble (..)
    , freshness
    , positionLines
    , track
    , untracked
    )

data State = State
    { mode :: Mode
    , size :: Size
    , hue, brightness :: Double
    , camera :: Camera
    , hand :: Hand
    , covered :: Double
      -- ^ How much of the display is behind the keyboard, from its bottom up.
    , scrolled :: Double
      -- ^ How far the open list is, in dp.
    , plan :: Plan
    , sheets :: Map Sheet Held
    , credits :: Map Kind Double
      -- ^ Whose the map is, each until it has been shown for long enough.
    , downloads :: Downloads
    , served :: Bool
      -- ^ There is a service to fetch from.
    , found :: Bool
      -- ^ The sheets have been looked for.
    , emptied :: Int
      -- ^ How often the maps were deleted.
    , elevations :: Map Place Double
    , measured :: Set Place
      -- ^ The places whose elevations have been asked for.
    , tracking :: Tracking
    , closing :: Closing
      -- ^ To navigation's destination.
    , asked :: Bool
      -- ^ The user has been asked for the phone's position.
    , cleared :: Set Advisory
      -- ^ Those in force that the user has cleared.
    , now :: Double
      -- ^ The time as last heard: see 'Event'.
    , clock :: Clock
    , inSight :: Bool
    , asRead :: Settings
    , notUnderstood :: Map Int (Set Text)
      -- ^ The members of the points' documents that this build must leave alone.
    , routesNotUnderstood :: Set Text
      -- ^ The names of the routes that it must.
    , saved :: Document
      -- ^ What the store has, as far as this build understands it.
    , savedPoints :: Map Int Document
    , savedRoutes :: Map Text Document
    , unsaved :: Bool
      -- ^ The last save failed.
    }
    deriving (Eq, Show)

-- | What the fingers are at, or what a swipe left moving.
data Hand
    = Idle
    | -- | With where the finger landed, while it may be for a tap.
      OnMap Hold (Maybe Point)
    | -- | One draws a box around points: from its first corner to the opposite
      -- one.
      Boxing Point Point
    | OnTarget Pressing
    | -- | The touch has nothing more to do.
      Spent
    | MapGlides Glide
    | ListGlides Glide
    | -- | On to a row, by how far the list is scrolled there.
      RowsGlide Glide Double
    | RowsLatch Latch Double
    deriving (Eq, Show)

-- | The finger that landed on something other than the map.
data Pressing = Pressing
    { target :: Target
    , finger :: Int
    , from :: Point
    , trail :: [(Double, Point)]
      -- ^ When it was where, the last first.
    , dragging :: Bool
      -- ^ It has gone too far for a tap.
    }
    deriving (Eq, Show)

-- | Times are in seconds since the phone started. Those of touches and frames
-- leave out its sleep; the others don't.
data Event
    = Resized Size
    | Touched Touch
    | -- | The display is about to be drawn; heard while something moves.
      Framed Double
    | -- | Every second or so, while the app can be seen.
      Ticked Double Clock
    | -- | The keyboard is now over so much of the display's bottom.
      Covered Double
    | -- | The user entered this in the prompt's field.
      Entered Text
    | -- | These changes are in the store now.
      Saved Changes
    | -- | A save failed.
      SaveFailed
    | -- | The app can be seen from now on.
      CameUp
    | -- | The app is no longer to be seen.
      WentAway
    | -- | The sheets there are, and when they were looked for.
      Found Double (Map Sheet Held)
    | -- | So much of the piece asked for is here, in percent. Pieces are known
      -- by their number: one that was put off can still be heard of.
      Came Int Int
    | -- | It ended at this time, and that is now there of its sheet.
      Fetched Double Int (Either Failure Held)
    | -- | The service said at this time which archives it has of the sheet it
      -- was asked about, by their hashes, and that is now known of the phone's.
      Learned Double Int (Either Failure (Map Part Text, Held))
    | -- | The elevations there are, of those asked for.
      Measured (Map Place Double)
    | -- | The app has the user's attention, as also after a question of
      -- Android's.
      CameToFront
    | -- | The phone said this of its position.
      Reported Report

-- | What an event has the phone do, besides showing what the state is.
data Effect
    = -- | Write these to the store.
      Save Changes
    | -- | The text entered won't do: show that, and leave it there.
      Refuse
    | -- | Look for the sheets on the phone, and tell what was 'Found'.
      FindSheets
    | -- | Draw the map anew: it has other sheets than before.
      DrawSheets
    | -- | Fetch this piece and no other, telling of it by this number.
      Fetch Int Piece
    | -- | The same for one that the phone has an older one of, unless the
      -- network is paid for by the byte.
      Renew Int Piece
    | -- | Ask what the service has of this sheet, telling what was 'Learned' by
      -- this number.
      AskAbout Int Sheet
    | -- | Fetch nothing, delete all sheets, and keep new ones elsewhere.
      EmptyMaps
    | -- | Tell the elevations of these places, by the archive that has them.
      Measure (Map FilePath (Set Place))
    | -- | Follow the phone's position from now on, also out of sight, unless
      -- it is followed already.
      FollowPosition
    | -- | Have Android ask whether the app may.
      AskForPosition
    deriving (Eq, Show)

-- | The app as it opens at this time, with these settings, points' documents
-- and routes' documents, and whether there is a service to fetch sheets from.
started :: Clock -> Bool -> Settings -> Map Int Value -> Map Text Value -> State
started clock served settings documents routes =
    state
        { saved = document state
        , savedPoints = pointDocument <$> state.plan.points
        , savedRoutes = routeDocuments state.plan.routes
        }
    where
        state =
            State
                { mode = MapMode (startingPage settings)
                , size = Size{width = 0, height = 0}
                , hue = valueOr initialHue settings.hue
                , brightness = valueOr initialBrightness settings.brightness
                , camera
                , hand = Idle
                , covered = 0
                , scrolled = 0
                , plan =
                    unplanned
                        { points = fst <$> found
                        , routes = (fst routesRead){current = valueOr unplanned.routes.current settings.currentRoute}
                        , navigation = valueOr setOut settings.navigation
                        }
                , sheets = Map.empty
                , credits = Map.empty
                , downloads = noDownloads
                , served
                , found = False
                , emptied = 0
                , elevations = Map.empty
                , measured = Set.empty
                , tracking = untracked
                , closing = notClosing
                , asked = False
                , cleared = Set.empty
                , now = 0
                , clock
                , inSight = False
                , asRead = settings
                , notUnderstood = snd <$> found
                , routesNotUnderstood = snd routesRead
                , saved = Map.empty
                , savedPoints = Map.empty
                , savedRoutes = Map.empty
                , unsaved = False
                }
        camera = valueOr beginning settings.camera
        found = Map.mapMaybe pointFrom documents
        routesRead = routesFrom routes

document :: State -> Document
document state =
    settingsDoc
        state.hue
        state.brightness
        (mapOf state.mode)
        state.camera
        state.plan.routes.current
        state.plan.navigation

-- | The state after an event, and what the phone is to do. Settings are saved
-- once the fingers and what they set going have come to rest, but not each time
-- that the phone's position moves the map. What isn't 'Saved' is saved again
-- with the next such event.
step :: State -> Event -> (State, [Effect])
step before event
    | after.hand `elem` [Idle, Spent]
    , not passing =
        if changes == Changes{settings = Map.empty, points = unchanged, routes = unchanged}
            then (after{unsaved = False}, others)
            else (after, Save changes : others)
    | otherwise = (after, others)
    where
        heard = settled (wanting (happened event before))
        toMeasure = unmeasured heard
        after = heard{measured = heard.measured <> fold toMeasure}
        wanting state =
            if fetching state
                then state{downloads = want state.now state.sheets (needs state) state.downloads}
                else state
        -- Out of sight, what was begun goes on, but nothing is tried again.
        fetching state =
            state.served && state.found && state.hand `elem` [Idle, Spent] && case event of
                Fetched _ _ _ -> True
                Learned _ _ _ -> True
                _ -> state.inSight
        settled state =
            state
                { cleared = state.cleared `Set.intersection` active state
                , mode = onPointPage (keepReviewing (destination state.plan) state.plan.points) state.mode
                , notUnderstood = state.notUnderstood `Map.intersection` state.plan.points
                  -- Whatever took the finger off it.
                , scrolled = case rolling state of
                    Just rows | state.hand == Idle -> rows.pitch * fromIntegral (min rows.end (firstRow rows state))
                    _ -> state.scrolled
                }
        passing = case event of
            -- Nobody may touch the phone for hours after it has passed a point.
            Reported _ -> after.plan.navigation == before.plan.navigation && not before.unsaved
            Ticked _ _ -> True
            Came _ _ -> True
            Fetched _ _ _ -> True
            Learned _ _ _ -> True
            Saved _ -> True
            SaveFailed -> True
            Measured _ -> True
            _ -> False
        drawn state = Map.map (\held -> (held.map, held.kind, held.contours)) state.sheets
        changes =
            Changes
                { settings = settingsChanged after.asRead after.saved (document after)
                , points = editsOf after.notUnderstood after.savedPoints (pointDocument <$> after.plan.points)
                , routes =
                    editsOf
                        (Map.fromSet (const (Set.singleton "points")) after.routesNotUnderstood)
                        after.savedRoutes
                        (routeDocuments after.plan.routes)
                }
        others =
            [Refuse | Entered text <- [event], Nothing <- [enteredIn before text]]
                <> [FindSheets | CameUp <- [event]]
                <> [EmptyMaps | after.emptied /= before.emptied]
                <> [DrawSheets | drawn after /= drawn before]
                <> [ case coming.need of
                        Lacking -> Fetch after.downloads.number coming.piece
                        Unsure -> AskAbout after.downloads.number coming.piece.sheet
                        Older -> Renew after.downloads.number coming.piece
                   | after.downloads.number /= before.downloads.number
                   , Just coming <- [after.downloads.coming]
                   ]
                <> [Measure toMeasure | not (Map.null toMeasure)]
                <> [FollowPosition | CameToFront <- [event]]
                <> [AskForPosition | after.asked && not before.asked]

happened :: Event -> State -> State
happened event state = case event of
    Resized size ->
        state
            { size
            , camera = within (mapSize size) state.camera
            , scrolled = min (listEnd state{size}) state.scrolled
            , hand = Idle
            }
    CameUp -> state{inSight = True, downloads = askAnew state.downloads}
    CameToFront -> state
    Covered covered -> state{covered}
    Measured elevations -> state{elevations = elevations <> state.elevations}
    Entered text -> maybe state (\(plan, mode) -> state{plan, mode}) (enteredIn state text)
    Saved changes ->
        state
            { saved = changes.settings <> state.saved
            , savedPoints = edited changes.points state.savedPoints
            , savedRoutes = edited changes.routes state.savedRoutes
            , unsaved = False
            }
    SaveFailed -> state{unsaved = True}
    WentAway -> state{hand = Idle, inSight = False}
    Ticked now clock -> state{now, clock, credits = Map.filter (> now) state.credits}
    Reported (Unavailable Refused) | not state.asked -> state{asked = True}
    Reported report ->
        centered (navigated report state){tracking = track report state.tracking, now = max state.now (heardAt report)}
    Found now sheets -> having now sheets state{found = True}
    Came number percent | number == state.downloads.number -> state{downloads = comes percent state.downloads}
    Came _ _ -> state
    Fetched now number outcome
        | number == state.downloads.number
        , Just coming <- state.downloads.coming ->
            having
                now
                (either (const id) (Map.insert coming.piece.sheet) outcome state.sheets)
                state{downloads = ended now (either Just (const Nothing) outcome) state.downloads}
        | otherwise -> state
    Learned now number outcome
        | number == state.downloads.number
        , Just coming <- state.downloads.coming -> case outcome of
            Left why -> state{downloads = ended now (Just why) state.downloads}
            Right (hashes, held) ->
                having
                    now
                    (Map.insert coming.piece.sheet held state.sheets)
                    state{downloads = learned now hashes state.downloads}
        | otherwise -> state
    Framed now -> case state.hand of
        MapGlides glide ->
            let (way, next) = glideOn now glide
             in state{camera = pan (mapSize state.size) way state.camera, hand = maybe Idle MapGlides next}
        ListGlides glide ->
            let (way, next) = glideOn now glide
             in (scrollOn (-way.y) state){hand = maybe Idle ListGlides next}
        RowsGlide glide end ->
            let (way, next) = glideOn now glide
                state' = scrollOn (rolled state way) state
                past = state'.scrolled - end
                arrived = signum past /= signum (state.scrolled - end)
             in case next of
                    Just on | not arrived -> state'{hand = RowsGlide on end}
                    _ ->
                        state'
                            { hand =
                                RowsLatch Latch{since = now, past, speed = maybe 0 (rolled state . (.speed)) next} end
                            }
        RowsLatch latch end ->
            let (past, next) = latchOn now latch
             in (scrollTo (end + past) state){hand = maybe Idle (`RowsLatch` end) next}
        _ -> state
    Touched touch -> touched touch state

-- | The plan and the mode after this is entered in the open prompt, if it can
-- take that.
enteredIn :: State -> Text -> Maybe (Plan, Mode)
enteredIn state text = case (pointPageIn state.mode, routePageIn state.mode) of
    (Just page, _) -> do
        (points, page') <- entered text (state.plan.points, page)
        pure (withPoints points state.plan, onPointPage (const page') state.mode)
    (_, Just page) -> do
        page' <- RoutePage.entered text state.plan page
        pure (state.plan, onRoutePage (const page') state.mode)
    _ -> Nothing

onPoints :: State -> (Points, PointPage) -> State
onPoints state (points, page) =
    state{plan = withPoints points state.plan, mode = onPointPage (const page) state.mode}

-- | With these sheets, whose credits show from this time on.
having :: Double -> Map Sheet Held -> State -> State
having now sheets state =
    state
        { sheets
        , now = max now state.now
        , credits = new <> (state.credits `Map.intersection` kinds sheets)
        }
    where
        kinds held = Map.fromList [(sheet.kind, now + 120) | sheet <- Map.elems held]
        new = kinds sheets `Map.difference` kinds state.sheets

-- | The sheets that the display needs.
needs :: State -> Needed
needs state = neededBy state.size (sight state)

heardAt :: Report -> Double
heardAt = \case
    Following now -> now
    Fixed fix -> fix.at
    Unavailable _ -> 0

-- | Navigation goes on by where the phone is now, before that is 'track'ed.
navigated :: Report -> State -> State
navigated report state = case report of
    Fixed fix
        | state.tracking.fix /= Just fix ->
            let plan = state.plan{navigation = arrive ((.place) <$> state.tracking.fix) fix.place state.plan}
             in state
                    { plan
                    , closing = case heading plan of
                        Just (_, place) -> closer place fix.at (distanceKm fix.place place) state.closing
                        Nothing -> notClosing
                    }
    _ -> state

-- | The number of navigation's destination, and its place.
heading :: Plan -> Maybe (Int, Place)
heading plan = do
    index <- destination plan
    point <- Map.lookup index plan.points
    pure (index, point.place)

-- | Under the crosshairs, the map is where the phone is.
centered :: State -> State
centered state = case ((mapOf state.mode).centering, state.tracking.fix) of
    (OnPosition, Just fix) -> state{camera = centerOn (mapSize state.size) fix.place state.camera}
    _ -> state

-- | The advisories in force.
active :: State -> Set Advisory
active state =
    advisories
        state.unsaved
        state.now
        state.tracking
        (trouble state.sheets (needs state) state.downloads)
        (Map.keysSet state.credits)

-- | The map as MapLibre has it, in whole dp.
mapSize :: Size -> Size
mapSize size = Size{width = up size.width, height = up size.height}
    where
        up value = fromIntegral (ceiling value :: Int)

touched :: Touch -> State -> State
touched touch state = case (touch.change, state.hand) of
    -- A touch begins with one finger, whatever went before.
    (Landed finger, _)
        | Map.size touch.fingers == 1
        , Just at <- Map.lookup finger touch.fingers ->
            state
                { hand = case targetAt (screen state) at of
                    Nothing | Just _ <- boxed =<< pointPageIn state.mode -> Boxing at at
                    -- One that stops a glide is for nothing more.
                    Nothing -> OnMap (grab touch) (if moving state then Nothing else Just at)
                    Just target ->
                        OnTarget
                            Pressing
                                { target
                                , finger
                                , from = at
                                , trail = [(touch.time, at)]
                                , dragging = moving state && case target of InRows _ -> True; _ -> False
                                }
                }
    (_, OnMap hold landed)
        | Lifted finger <- touch.change
        , Just at <- Map.lookup finger touch.fingers
        , Just _ <- still landed
        , Just act <- mapTap state.mode ->
            (act at state){hand = Idle}
        -- Where a tap is for something, it leaves the map where it is.
        | Moved <- touch.change
        , Just _ <- landed
        , Just _ <- mapTap state.mode ->
            maybe state{hand = OnMap (grab touch) Nothing} (const state) (still landed)
        | otherwise ->
            let act = case (mapOf state.mode).centering of Loose -> drag; OnPosition -> wheel
                (next, camera) = act (mapSize state.size) (mapOf state.mode).orientation touch hold state.camera
             in state{camera, hand = either (maybe Idle MapGlides) (`OnMap` still landed) next}
    -- Then they pinch.
    (Landed _, Boxing _ _) -> state{hand = OnMap (grab touch) Nothing}
    (Moved, Boxing from _) | [at] <- Map.elems touch.fingers -> boxing from at state{hand = Boxing from at}
    (Lifted _, Boxing _ _) -> state{hand = Idle}
    (Cancelled, Boxing _ _) -> state{hand = Idle}
    (_, OnTarget pressing) -> onTarget touch pressing state
    (Lifted _, Spent) | Map.size touch.fingers <= 1 -> state{hand = Idle}
    (Cancelled, Spent) -> state{hand = Idle}
    _ -> state
    where
        -- Where the finger landed, while it is alone and has not gone far.
        still landed = case (landed, Map.elems touch.fingers) of
            (Just from, [at]) | not (strayed from at) -> Just from
            _ -> Nothing

-- | What a tap on the map does, if anything, by where it is.
mapTap :: Mode -> Maybe (Point -> State -> State)
mapTap mode = case (pointPageIn mode, routePageIn mode) of
    (Just page, _) -> do
        tap <- tapFor page
        pure $ \at state -> case tap of
            ReviewPoint -> onPoints state (state.plan.points, maybe id review (touches at state) page)
            PlacePoint -> onPoints state (placed (shows' at state) (state.plan.points, page))
    (_, Just page) -> Just $ \at state ->
        let (plan, page') = RoutePage.tapped (shows' at state) (touches at state) (state.plan, page)
            after = state{plan, mode = onRoutePage (const page') state.mode}
         in if theRoute plan.routes /= theRoute state.plan.routes && page'.format == RoutePage.Drawing
                then toEnd after
                else after
    _ -> Nothing
    where
        touches at state = pick (whereIs state) state.plan.points at
        shows' at state = placeAt (mapSize state.size) state.camera at

-- | Selects the points in a box, once it is more than a tap.
boxing :: Point -> Point -> State -> State
boxing from to state = case boxed =<< pointPageIn state.mode of
    Just with
        | strayed from to ->
            onPoints
                state
                ( state.plan.points
                , with (Map.keysSet (Map.filter (inside . whereIs state . (.place)) state.plan.points))
                )
    _ -> state
    where
        inside at = between from.x to.x at.x && between from.y to.y at.y
        between a b value = value >= min a b && value <= max a b

-- | Where on the display a place is.
whereIs :: State -> Place -> Point
whereIs state = onDisplay (mapSize state.size) state.camera

-- | What the finger that landed on a target does.
onTarget :: Touch -> Pressing -> State -> State
onTarget touch pressing state = case touch.change of
    Cancelled -> state{hand = Idle}
    Landed _ -> state
    Moved -> maybe state move here
    Lifted finger
        | finger /= pressing.finger -> state
        | otherwise -> done (maybe state move here)
    where
        here = Map.lookup pressing.finger touch.fingers
        move at =
            dragged
                (alongTo - alongFrom)
                state{hand = OnTarget pressing{trail = (touch.time, at) : take 20 pressing.trail, dragging}}
            where
                dragging = pressing.dragging || far
                far = strayed pressing.from at
                along point =
                    let way = Point{x = point.x - pressing.from.x, y = point.y - pressing.from.y}
                     in case pressing.target of InRows _ -> rolled state way; _ -> -way.y
                alongTo = if dragging then along at else 0
                alongFrom
                    | pressing.dragging, (_, last') : _ <- pressing.trail = along last'
                    -- A drag counts from where it stopped being a tap.
                    | dragging = signum (along at) * min slop (abs (along at))
                    | otherwise = 0
        dragged way after
            | way == 0 = after
            | otherwise = case pressing.target of
                InMenu menu -> dragMenu menu way after
                Scroll -> scrollOn way after
                InRows _ -> scrollOn way after
                _ -> after
        done after = case after.hand of
            OnTarget now
                | now.dragging -> case (now.target, speedOf touch.time now.trail) of
                    (Scroll, Just speed) -> lifted{hand = ListGlides Glide{since = touch.time, speed = speed{x = 0}}}
                    (InRows _, speed) -> lifted{hand = latching touch.time speed after}
                    _ -> lifted
                | otherwise -> tapped now.target lifted
            _ -> after
            where
                lifted = after{hand = if Map.size touch.fingers <= 1 then Idle else Spent}

-- | How a list of rows goes on when a finger lets go of it at this speed: to a
-- row.
latching :: Double -> Maybe Point -> State -> Hand
latching now speed state = case rolling state of
    Nothing -> Idle
    Just rows -> RowsGlide (maybe (glideOf now (by (end - state.scrolled))) thrown speed) end
        where
            by far = Point{x = far * rows.toEnd.x, y = far * rows.toEnd.y}
            thrown it = Glide{since = now, speed = by (rolled state it)}
            rests = state.scrolled + maybe 0 (rolled state . reach . thrown) speed
            end = max 0 (min (listEnd state) (rows.pitch * fromIntegral (round (rests / rows.pitch) :: Int)))

-- | Whether a finger that landed at the first point and is at the second has
-- gone too far for a tap.
strayed :: Point -> Point -> Bool
strayed from at = max (abs (at.x - from.x)) (abs (at.y - from.y)) > slop

-- | How far a finger may stray in a tap, in dp.
slop :: Double
slop = 18

tapped :: Target -> State -> State
tapped = \case
    Press action -> pressed action
    InMenu _ -> pressed CloseMenu
    ClearAdvisories -> \state -> state{cleared = active state}
    Scroll -> id
    InRows action -> maybe id pressed action
    Dead -> id

pressed :: Action -> State -> State
pressed action state =
    ( case action of
        ToggleCenter -> centered
        DeleteMaps -> emptying
        Acquire index -> on index
        OnRoute ToggleAdding | sawLast -> toEnd
        _ -> id
    )
        state
            { plan
            , mode
            , camera = case (mapOf mode).orientation of
                NorthUp -> faceNorth state.camera
                Free -> state.camera
            , scrolled = case action of
                ToggleLicense -> 0
                TogglePointMenu -> 0
                ToggleRoute -> 0
                ToggleRouteMenu -> 0
                NextPage
                    | Just rows <- rolling state ->
                        toRow rows (nextPage rows.each rows.end (firstRow rows state))
                PageBefore
                    | Just rows <- rolling state ->
                        toRow rows (pageBefore rows.each (firstRow rows state))
                _ -> state.scrolled
            }
    where
        (plan, mode) = press action (state.plan, state.mode)
        toRow rows row = rows.pitch * fromIntegral row
        -- END was next: ADD has a use for it.
        sawLast = maybe False (\rows -> firstRow rows state >= rows.end - 1) (rolling state)
        on index now = case Map.lookup index now.plan.points of
            Just point -> now{camera = centerOn (mapSize now.size) point.place now.camera}
            Nothing -> now
        emptying now =
            now
                { sheets = Map.empty
                , credits = Map.empty
                , elevations = Map.empty
                , measured = Set.empty
                , emptied = now.emptied + 1
                , downloads = noDownloads{number = now.downloads.number}
                }

-- | A drag up in a menu by these dp.
dragMenu :: Menu -> Double -> State -> State
dragMenu menu up state = case menu of
    ZoomMenu -> state{camera = zoomBy (mapSize state.size) (-(up / 64)) state.camera}
    BrightnessMenu -> state{brightness = adjustBrightness (up / column) state.brightness}
    HueMenu -> state{hue = adjustHue (up / column) state.hue}
    where
        column = fromIntegral columnSlots * keyHeight

-- | Moves the open list on by these dp.
scrollOn :: Double -> State -> State
scrollOn way state = scrollTo (state.scrolled + way) state

toEnd :: State -> State
toEnd state = scrollTo (listEnd state) state

scrollTo :: Double -> State -> State
scrollTo far state = state{scrolled = max 0 (min (listEnd state) far)}

-- | How far the open list can be scrolled.
listEnd :: State -> Double
listEnd state = case rolling state of
    Just rows -> rows.pitch * fromIntegral rows.end
    Nothing -> scrollEnd state.size (creditsOf (Map.elems state.sheets))

-- | A list that comes to rest on its rows.
data Rolling = Rolling
    { pitch :: Double
      -- ^ From one row to the next, in dp.
    , each :: Int
      -- ^ How many show at a time.
    , end :: Int
      -- ^ The first row there is to see when it is scrolled all the way.
    , toEnd :: Point
      -- ^ Which way a finger takes it there, as a way of 1 dp.
    }

-- | The one that is open.
rolling :: State -> Maybe Rolling
rolling state = case (state.mode, routePageIn state.mode) of
    (PointMenuMode _ _, _) ->
        Just
            Rolling
                { pitch = keyHeight
                , each = PointMenu.rowsShown
                , end = PointMenu.lastStart (Map.size state.plan.points)
                , toEnd = Point{x = 0, y = -1}
                }
    (RouteMenuMode _ _, _) ->
        Just
            Rolling
                { pitch = rowPitch state.size.width
                , each = RouteMenu.columnsShown
                , end = RouteMenu.lastStart
                , toEnd = Point{x = -1, y = 0}
                }
    -- It runs up its window.
    (_, Just _) ->
        Just
            Rolling
                { pitch = keyHeight
                , each = RoutePage.rowsShown
                , end = RoutePage.lastStart state.plan
                , toEnd = Point{x = 0, y = 1}
                }
    _ -> Nothing

-- | How far a finger's way takes that list on.
rolled :: State -> Point -> Double
rolled state way = maybe 0 (\rows -> way.x * rows.toEnd.x + way.y * rows.toEnd.y) (rolling state)

-- | The row nearest to where it is.
firstRow :: Rolling -> State -> Int
firstRow rows state = round (state.scrolled / rows.pitch)

-- | The places of points that there is an elevation to be had for and that
-- hasn't been asked for, by the archive that has it.
unmeasured :: State -> Map FilePath (Set Place)
unmeasured state =
    Map.fromListWith
        (<>)
        [ (archive, Set.singleton point.place)
        | point <- Map.elems state.plan.points
        , point.place `Set.notMember` state.measured
        , let tile = fst (tileAt (maximum grids) point.place)
        , Just archive <-
            [(.elevation) =<< Map.lookup Sheet{zoom = tile.zoom, column = tile.column, row = tile.row} state.sheets]
        ]

-- | Whether the display is to be drawn anew though no finger moves.
moving :: State -> Bool
moving state = case state.hand of
    MapGlides _ -> True
    ListGlides _ -> True
    RowsGlide _ _ -> True
    RowsLatch _ _ -> True
    _ -> False

screen :: State -> Screen
screen state =
    Screen
        { Shell.size = state.size
        , Shell.mode = state.mode
        , Shell.offLimits =
            -- Nothing would bring them back.
            offLimitsOf state.asRead
                <> Set.fromList
                    [ OnRoute edit
                    | locked state.plan.routes.current
                    , edit <- [ToggleAdding, ToggleDrawing, ToggleRemoving]
                    ]
                <> Set.fromList
                    [OnRoutes EmptyRoute | RouteMenuMode _ (Emptying (Just name)) <- [state.mode], locked name]
                <> Set.fromList [AskToDeleteMaps | not state.served]
                <> Set.fromList
                    [ OnPoints ToggleType
                    | Just page@PointPage{format = Editing _} <- [page']
                    , Just index <- [reviewed page]
                    , index `Map.member` Map.filter (not . Set.null) state.notUnderstood
                    ]
        , Shell.hue = state.hue
        , Shell.brightness = state.brightness
        , Shell.gridStatus = gridStatus (gridSquare state.size * metersPerDp state.camera / 1000)
        , Shell.mapPercent = mapPercent state.downloads
        , credits = case state.mode of
            LicenseMode _ -> creditsOf (Map.elems state.sheets)
            _ -> []
        , Shell.advisories = advisoryText <$> Set.toList (active state `Set.difference` state.cleared)
        , Shell.scrolled = state.scrolled
        , Shell.position = if showsPosition state.mode then positionLines state.now state.tracking else Nothing
        , Shell.heading = case (state.mode, here, heading state.plan) of
            (MapMode _, Just from, Just (_, to)) -> Just (headingText (magneticBearing state.clock from to))
            _ -> Nothing
        , Shell.ahead = if showsAhead state.mode then Just said' else Nothing
        , Shell.positionFreshness = freshness state.now state.tracking
        , Shell.points = state.plan.points
        , Shell.review = case (page', route) of
            (Just PointPage{format = Adding Placing}, _) -> Just (nextLines (nextIndex state.plan.points))
            (_, Just RoutePage{format = RoutePage.Drawing}) -> Just (nextLines (nextIndex state.plan.points))
            (_, Just RoutePage{format = RoutePage.Adding _}) -> Nothing
            (_, Just RoutePage{picked = Just index}) ->
                routeLines state.clock here (via state.plan index) index <$> Map.lookup index state.plan.points
            _ -> do
                index <- reviewed =<< page'
                said index <$> Map.lookup index state.plan.points
        , Shell.route = RoutePage.window (state.scrolled / keyHeight) state.plan <$> route
        , Shell.listing = case state.mode of
            PointMenuMode _ expanded -> Just (listing said expanded (state.scrolled / keyHeight) state.plan.points)
            _ -> Nothing
        , Shell.band = case state.mode of
            RouteMenuMode _ picking -> Just (band (state.scrolled / rowPitch state.size.width) picking state.plan)
            _ -> Nothing
        , Shell.prompt = maybe (RoutePage.prompted =<< route) (promptOf here state.plan.points) page'
        , Shell.covered = state.covered
        , Shell.box = case state.hand of
            Boxing from to | strayed from to -> Just (from, to)
            _ -> Nothing
        }
    where
        locked = (`Set.member` state.routesNotUnderstood)
        page' = pointPageIn state.mode
        route = routePageIn state.mode
        here = (.place) <$> state.tracking.fix
        said' = case heading state.plan of
            Nothing -> Ahead{name = "", distance = Nothing, speed = Nothing, time = Nothing}
            Just (index, place) ->
                let distance = (`distanceKm` place) <$> here
                    speed = if state.closing.toward == Just place then closingSpeed state.closing else Nothing
                 in Ahead{name = indexText index, distance, speed, time = join (timeLeft <$> distance <*> speed)}
        said index point = reviewLines state.clock here (Map.lookup point.place state.elevations) index point

-- | Where the map is looked at from now: RT MENU has it show the current route,
-- if there is one, in its window.
sight :: State -> Camera
sight state = case state.mode of
    RouteMenuMode _ _
        | Just camera <-
            fitted (mapSize state.size) window [(mark.place, reachOf mark) | mark <- marks ink Set.empty onRoute] ->
            camera
    _ -> state.camera
    where
        ink = chromeInk state.hue
        onRoute = state.plan.points `Map.restrictKeys` Set.fromList (theRoute state.plan.routes)
        window =
            let Rect{left, top, right, bottom} = previewWindow state.size
             in Rect{left = left + clear, top = top + clear, right = right - clear, bottom = bottom - clear}
        -- Between the marks and the window's frame.
        clear = 12

-- | The user's points as the map shows them.
pointMarks :: State -> [Mark]
pointMarks state =
    marks
        (chromeInk state.hue)
        (foldMap highlighted page <> foldMap (foldMap Set.singleton . (.picked)) (routePageIn state.mode))
        (maybe id shown page state.plan.points)
    where
        page = pointPageIn state.mode

-- | The current route as the map shows it.
routeCourse :: State -> Course
routeCourse state = course (chromeInk state.hue) ((.place) <$> state.tracking.fix) state.plan

-- | The phone's position as the map shows it: its accuracy only beside the
-- window that has the number, and only while it says anything.
whereabouts :: State -> Maybe Whereabouts
whereabouts state = marked <$> state.tracking.fix
    where
        marked fix =
            Whereabouts
                { place = fix.place
                , freshness = fresh
                , accuracy = if showsPosition state.mode && fresh == Live then fix.accuracy else Nothing
                }
        fresh = freshness state.now state.tracking
