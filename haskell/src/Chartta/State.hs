{-# LANGUAGE StrictData #-}

-- | All that the app is at one time, what happens to it, and what of it is to
-- be seen.
module Chartta.State
    (State (..), Hand (..), Event (..), Effect (..), started, step, screen, moving, whereabouts, pointMarks)
where

import Data.Aeson (Value)
import Data.Foldable (fold)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Advisories (Advisory, advisories, advisoryText)
import Chartta.Archive (Kind)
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
import Chartta.Documents (Changes (..), Document, edited, editsOf, pointDocument, pointFrom, unchanged)
import Chartta.Downloads
    ( Coming (..)
    , Downloads (..)
    , Needed
    , Piece (..)
    , askAnew
    , comes
    , ended
    , mapPercent
    , neededBy
    , noDownloads
    , trouble
    , want
    )
import Chartta.Elevation (tileAt)
import Chartta.Fetch (Failure)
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
import Chartta.Marks (Mark, marks, pick)
import Chartta.Mode
    ( Action (..)
    , Centering (..)
    , MapPage (..)
    , Menu (..)
    , Mode (..)
    , Orientation (..)
    , mapOf
    , onPointPage
    , pointPageIn
    , press
    , showsPosition
    )
import Chartta.PointMenu (lastStart, listing, nextPage, pageBefore)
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
import Chartta.Points (Points, Waypoint (..), nextIndex)
import Chartta.Review (nextLines, reviewLines)
import Chartta.Settings (Settings, offLimitsOf, settingsChanged, settingsDoc, startingPage, valueOr)
import Chartta.Settings qualified as Settings
import Chartta.Sheets (Held (..), Sheet (..), grids)
import Chartta.Shell (Screen (Screen), Target (..), columnSlots, keyHeight, scrollEnd, targetAt)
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
      -- ^ How far the licenses or the point menu are, in dp.
    , points :: Points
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
    , saved :: Document
      -- ^ What the store has, as far as this build understands it.
    , savedPoints :: Map Int Document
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
    | -- | On to the first row there is to see, by how far it is scrolled then.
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

-- | The app as it opens at this time, with these settings and points'
-- documents, and whether there is a service to fetch sheets from.
started :: Clock -> Bool -> Settings -> Map Int Value -> State
started clock served settings documents = state{saved = document state, savedPoints = pointDocument <$> state.points}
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
                , points = fst <$> found
                , sheets = Map.empty
                , credits = Map.empty
                , downloads = noDownloads
                , served
                , found = False
                , emptied = 0
                , elevations = Map.empty
                , measured = Set.empty
                , tracking = untracked
                , asked = False
                , cleared = Set.empty
                , now = 0
                , clock
                , inSight = False
                , asRead = settings
                , notUnderstood = snd <$> found
                , saved = Map.empty
                , savedPoints = Map.empty
                , unsaved = False
                }
        camera = valueOr beginning settings.camera
        found = Map.mapMaybe pointFrom documents

document :: State -> Document
document state = settingsDoc state.hue state.brightness (mapOf state.mode) state.camera

-- | The state after an event, and what the phone is to do. Settings are saved
-- once the fingers and what they set going have come to rest, but not each time
-- that the phone's position moves the map. What isn't 'Saved' is saved again
-- with the next such event.
step :: State -> Event -> (State, [Effect])
step before event
    | after.hand `elem` [Idle, Spent]
    , not passing =
        if Map.null changed && edits == unchanged
            then (after{unsaved = False}, others)
            else (after, Save Changes{settings = changed, points = edits} : others)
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
                _ -> state.inSight
        settled state =
            state
                { cleared = state.cleared `Set.intersection` active state
                , mode = onPointPage (keepReviewing state.points) state.mode
                , notUnderstood = state.notUnderstood `Map.intersection` state.points
                  -- Whatever took the finger off it.
                , scrolled =
                    if state.hand == Idle && inRows state
                        then rowHeight * fromIntegral (firstRow state)
                        else state.scrolled
                }
        passing = case event of
            Reported _ -> True
            Ticked _ _ -> True
            Came _ _ -> True
            Fetched _ _ _ -> True
            Saved _ -> True
            SaveFailed -> True
            Measured _ -> True
            _ -> False
        now = document after
        drawn state = Map.map (\held -> (held.map, held.kind, held.contours)) state.sheets
        changed = settingsChanged after.asRead after.saved now
        nowPoints = pointDocument <$> after.points
        edits = editsOf after.notUnderstood after.savedPoints nowPoints
        others =
            [Refuse | Entered text <- [event], Nothing <- [enteredIn before text]]
                <> [FindSheets | CameUp <- [event]]
                <> [EmptyMaps | after.emptied /= before.emptied]
                <> [DrawSheets | drawn after /= drawn before]
                <> [ Fetch after.downloads.number coming.piece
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
    Entered text -> maybe state (withPoints state) (enteredIn state text)
    Saved changes ->
        state
            { saved = changes.settings <> state.saved
            , savedPoints = edited changes.points state.savedPoints
            , unsaved = False
            }
    SaveFailed -> state{unsaved = True}
    WentAway -> state{hand = Idle, inSight = False}
    Ticked now clock -> state{now, clock, credits = Map.filter (> now) state.credits}
    Reported (Unavailable Refused) | not state.asked -> state{asked = True}
    Reported report -> centered state{tracking = track report state.tracking, now = max state.now (heardAt report)}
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
    Framed now -> case state.hand of
        MapGlides glide ->
            let (way, next) = glideOn now glide
             in state{camera = pan (mapSize state.size) way state.camera, hand = maybe Idle MapGlides next}
        ListGlides glide ->
            let (way, next) = glideOn now glide
             in (scrollBy way.y state){hand = maybe Idle ListGlides next}
        RowsGlide glide end ->
            let (way, next) = glideOn now glide
                state' = scrollBy way.y state
                past = state'.scrolled - end
                arrived = signum past /= signum (state.scrolled - end)
             in case next of
                    Just on | not arrived -> state'{hand = RowsGlide on end}
                    _ ->
                        state'
                            { hand = RowsLatch Latch{since = now, past, speed = maybe 0 (negate . (.speed.y)) next} end
                            }
        RowsLatch latch end ->
            let (past, next) = latchOn now latch
             in (scrollTo (end + past) state){hand = maybe Idle (`RowsLatch` end) next}
        _ -> state
    Touched touch -> touched touch state

-- | The points and their page after this is entered in its prompt, if it can
-- take that.
enteredIn :: State -> Text -> Maybe (Points, PointPage)
enteredIn state text = pointPageIn state.mode >>= \page -> entered text (state.points, page)

withPoints :: State -> (Points, PointPage) -> State
withPoints state (points, page) = state{points, mode = onPointPage (const page) state.mode}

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
needs state = neededBy state.size state.camera

heardAt :: Report -> Double
heardAt = \case
    Following now -> now
    Fixed fix -> fix.at
    Unavailable _ -> 0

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
mapTap mode = do
    page <- pointPageIn mode
    tap <- tapFor page
    pure $ \at state -> case tap of
        ReviewPoint -> withPoints state (state.points, maybe id review (pick (whereIs state) state.points at) page)
        PlacePoint -> withPoints state (placed (placeAt (mapSize state.size) state.camera at) (state.points, page))

-- | Selects the points in a box, once it is more than a tap.
boxing :: Point -> Point -> State -> State
boxing from to state = case boxed =<< pointPageIn state.mode of
    Just with
        | strayed from to ->
            withPoints
                state
                (state.points, with (Map.keysSet (Map.filter (inside . whereIs state . (.place)) state.points)))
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
                (upTo - upFrom)
                state{hand = OnTarget pressing{trail = (touch.time, at) : take 20 pressing.trail, dragging}}
            where
                dragging = pressing.dragging || far
                far = strayed pressing.from at
                up point = pressing.from.y - point.y
                upTo = if dragging then up at else 0
                upFrom
                    | pressing.dragging, (_, last') : _ <- pressing.trail = up last'
                    -- A drag counts from where it stopped being a tap.
                    | dragging = signum (up at) * min slop (abs (up at))
                    | otherwise = 0
        dragged up after
            | up == 0 = after
            | otherwise = case pressing.target of
                InMenu menu -> dragMenu menu up after
                Scroll -> scrollBy (-up) after
                InRows _ -> scrollBy (-up) after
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

-- | How the point menu goes on when a finger lets go of it at this speed: to a
-- row.
latching :: Double -> Maybe Point -> State -> Hand
latching now speed state = RowsGlide (maybe (glideOf now Point{x = 0, y = state.scrolled - end}) thrown speed) end
    where
        thrown it = Glide{since = now, speed = it{x = 0}}
        rests = state.scrolled - maybe 0 (\it -> (reach (thrown it)).y) speed
        end = max 0 (min (listEnd state) (rowHeight * fromIntegral (round (rests / rowHeight) :: Int)))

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
        _ -> id
    )
        state
            { points
            , mode
            , camera = case (mapOf mode).orientation of
                NorthUp -> faceNorth state.camera
                Free -> state.camera
            , scrolled = case action of
                ToggleLicense -> 0
                TogglePointMenu -> 0
                NextPage -> toRow (nextPage (Map.size state.points) (firstRow state))
                PageBefore -> toRow (pageBefore (firstRow state))
                _ -> state.scrolled
            }
    where
        (points, mode) = press action (state.points, state.mode)
        toRow row = rowHeight * fromIntegral row
        on index now = case Map.lookup index now.points of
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

-- | Moves the open list down by these dp.
scrollBy :: Double -> State -> State
scrollBy down state = scrollTo (state.scrolled - down) state

scrollTo :: Double -> State -> State
scrollTo down state = state{scrolled = max 0 (min (listEnd state) down)}

-- | How far the open list can be scrolled.
listEnd :: State -> Double
listEnd state
    | inRows state = rowHeight * fromIntegral (lastStart (Map.size state.points))
    | otherwise = scrollEnd state.size

inRows :: State -> Bool
inRows state = case state.mode of PointMenuMode _ _ -> True; _ -> False

-- | The row nearest to the top of the point menu.
firstRow :: State -> Int
firstRow state = round (state.scrolled / rowHeight)

-- | Of the point menu's.
rowHeight :: Double
rowHeight = keyHeight

-- | The places of points that there is an elevation to be had for and that
-- hasn't been asked for, by the archive that has it.
unmeasured :: State -> Map FilePath (Set Place)
unmeasured state =
    Map.fromListWith
        (<>)
        [ (archive, Set.singleton point.place)
        | point <- Map.elems state.points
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
        , Shell.advisories = advisoryText <$> Set.toList (active state `Set.difference` state.cleared)
        , Shell.scrolled = state.scrolled
        , Shell.position = if showsPosition state.mode then positionLines state.now state.tracking else Nothing
        , Shell.positionFreshness = freshness state.now state.tracking
        , Shell.points = state.points
        , Shell.review = case page' of
            Just PointPage{format = Adding Placing} -> Just (nextLines (nextIndex state.points))
            _ -> do
                index <- reviewed =<< page'
                said index <$> Map.lookup index state.points
        , Shell.listing = case state.mode of
            PointMenuMode _ expanded -> Just (listing said expanded (state.scrolled / rowHeight) state.points)
            _ -> Nothing
        , Shell.prompt = promptOf here state.points =<< page'
        , Shell.covered = state.covered
        , Shell.box = case state.hand of
            Boxing from to | strayed from to -> Just (from, to)
            _ -> Nothing
        }
    where
        page' = pointPageIn state.mode
        here = (.place) <$> state.tracking.fix
        said index point = reviewLines state.clock here (Map.lookup point.place state.elevations) index point

-- | The user's points as the map shows them.
pointMarks :: State -> [Mark]
pointMarks state = marks (chromeInk state.hue) (foldMap highlighted page) (maybe id shown page state.points)
    where
        page = pointPageIn state.mode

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
