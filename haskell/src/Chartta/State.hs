-- | All that the app is at one time, what happens to it, and what of it is to
-- be seen.
module Chartta.State
    (State (..), Hand (..), Event (..), Effect (..), started, step, screen, moving, whereabouts, pointMarks)
where

import Data.Aeson (Value)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Advisories (Advisory, advisories, advisoryText)
import Chartta.Archive (Kind)
import Chartta.Camera
    ( Camera (..)
    , Point (..)
    , Size (..)
    , beginning
    , centerOn
    , faceNorth
    , metersPerDp
    , onDisplay
    , pan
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
import Chartta.Fetch (Failure)
import Chartta.Hand (Change (..), Glide (..), Hold, Touch (..), drag, glideOn, grab, speedOf, wheel)
import Chartta.Look (adjustBrightness, adjustHue, chromeInk, gridSquare, gridStatus, initialBrightness, initialHue)
import Chartta.Marks (Mark, marks, pick)
import Chartta.Mode
    ( Action (..)
    , Centering (..)
    , MapPage (..)
    , Menu (..)
    , Mode (..)
    , Orientation (..)
    , SubPage (..)
    , keepReviewing
    , mapOf
    , press
    , review
    , reviewed
    , showsPosition
    )
import Chartta.Points (Points)
import Chartta.Review (reviewLines)
import Chartta.Settings (Settings, offLimitsOf, settingsChanged, settingsDoc, startingPage, valueOr)
import Chartta.Settings qualified as Settings
import Chartta.Sheets (Held (..), Sheet)
import Chartta.Shell (Screen (Screen), Target (..), columnSlots, keyHeight, scrollEnd, targetAt)
import Chartta.Shell qualified as Shell
import Chartta.Style (Whereabouts (..))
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
    , scrolled :: Double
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
    }
    deriving (Eq, Show)

-- | What the fingers are at, or what a swipe left moving.
data Hand
    = Idle
    | -- | With where the finger landed, while it may be for a tap.
      OnMap Hold (Maybe Point)
    | OnTarget Pressing
    | -- | The touch has nothing more to do.
      Spent
    | MapGlides Glide
    | ListGlides Glide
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
    | -- | These changes are in the store now.
      Saved Changes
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
    | -- | The app has the user's attention, as also after a question of
      -- Android's.
      CameToFront
    | -- | The phone said this of its position.
      Reported Report

-- | What an event has the phone do, besides showing what the state is.
data Effect
    = -- | Write these to the store.
      Save Changes
    | -- | Look for the sheets on the phone, and tell what was 'Found'.
      FindSheets
    | -- | Draw the map anew: it has other sheets than before.
      DrawSheets
    | -- | Fetch this piece and no other, telling of it by this number.
      Fetch Int Piece
    | -- | Fetch nothing, delete all sheets, and keep new ones elsewhere.
      EmptyMaps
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
                , scrolled = 0
                , points = fst <$> found
                , sheets = Map.empty
                , credits = Map.empty
                , downloads = noDownloads
                , served
                , found = False
                , emptied = 0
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
        (after, [Save Changes{settings = changed, points = edits} | not (Map.null changed && edits == unchanged)] <> others)
    | otherwise = (after, others)
    where
        after = settled (wanting (happened event before))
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
                , mode = keepReviewing state.points state.mode
                , notUnderstood = state.notUnderstood `Map.intersection` state.points
                }
        passing = case event of
            Reported _ -> True
            Ticked _ _ -> True
            Came _ _ -> True
            Fetched _ _ _ -> True
            Saved _ -> True
            _ -> False
        now = document after
        drawn state = Map.map (\held -> (held.map, held.kind, held.contours)) state.sheets
        changed = settingsChanged after.asRead after.saved now
        nowPoints = pointDocument <$> after.points
        edits = editsOf after.notUnderstood after.savedPoints nowPoints
        others =
            [FindSheets | CameUp <- [event]]
                <> [EmptyMaps | after.emptied /= before.emptied]
                <> [DrawSheets | drawn after /= drawn before]
                <> [ Fetch after.downloads.number coming.piece
                   | after.downloads.number /= before.downloads.number
                   , Just coming <- [after.downloads.coming]
                   ]
                <> [FollowPosition | CameToFront <- [event]]
                <> [AskForPosition | after.asked && not before.asked]

happened :: Event -> State -> State
happened event state = case event of
    Resized size ->
        state
            { size
            , camera = within (mapSize size) state.camera
            , scrolled = min (scrollEnd size) state.scrolled
            , hand = Idle
            }
    CameUp -> state{inSight = True, downloads = askAnew state.downloads}
    CameToFront -> state
    Saved changes ->
        state{saved = changes.settings <> state.saved, savedPoints = edited changes.points state.savedPoints}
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
        _ -> state
    Touched touch -> touched touch state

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
    advisories state.now state.tracking (trouble state.sheets (needs state) state.downloads) (Map.keysSet state.credits)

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
                    -- One that stops a glide is for nothing more.
                    Nothing -> OnMap (grab touch) (if moving state then Nothing else Just at)
                    Just target ->
                        OnTarget Pressing{target, finger, from = at, trail = [(touch.time, at)], dragging = False}
                }
    (_, OnMap hold landed)
        | Lifted finger <- touch.change
        , Just at <- Map.lookup finger touch.fingers
        , Just _ <- still landed
        , Just act <- mapTap state.mode ->
            (act at state){hand = Idle}
        | otherwise ->
            let act = case (mapOf state.mode).centering of Loose -> drag; OnPosition -> wheel
                (next, camera) = act (mapSize state.size) (mapOf state.mode).orientation touch hold state.camera
             in state{camera, hand = either (maybe Idle MapGlides) (`OnMap` still landed) next}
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
mapTap = \case
    MapMode MapPage{subPage = PointSubPage _} -> Just $ \at state ->
        state{mode = maybe id review (pick (onDisplay (mapSize state.size) state.camera) state.points at) state.mode}
    _ -> Nothing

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
                _ -> after
        done after = case after.hand of
            OnTarget now
                | now.dragging -> case (now.target, speedOf touch.time now.trail) of
                    (Scroll, Just speed) -> lifted{hand = ListGlides Glide{since = touch.time, speed = speed{x = 0}}}
                    _ -> lifted
                | otherwise -> tapped now.target lifted
            _ -> after
            where
                lifted = after{hand = if Map.size touch.fingers <= 1 then Idle else Spent}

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
    Dead -> id

pressed :: Action -> State -> State
pressed action state =
    (case action of ToggleCenter -> centered; DeleteMaps -> emptying; _ -> id)
        state
            { mode
            , camera = case (mapOf mode).orientation of
                NorthUp -> faceNorth state.camera
                Free -> state.camera
            , scrolled = if action == ToggleLicense then 0 else state.scrolled
            }
    where
        mode = press action state.mode
        emptying now =
            now
                { sheets = Map.empty
                , credits = Map.empty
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

-- | Moves the list of licenses down by these dp.
scrollBy :: Double -> State -> State
scrollBy down state = state{scrolled = max 0 (min (scrollEnd state.size) (state.scrolled - down))}

-- | Whether the display is to be drawn anew though no finger moves.
moving :: State -> Bool
moving state = case state.hand of
    MapGlides _ -> True
    ListGlides _ -> True
    _ -> False

screen :: State -> Screen
screen state =
    Screen
        { Shell.size = state.size
        , Shell.mode = state.mode
        , Shell.offLimits =
            -- Nothing would bring them back.
            offLimitsOf state.asRead <> Set.fromList [AskToDeleteMaps | not state.served]
        , Shell.hue = state.hue
        , Shell.brightness = state.brightness
        , Shell.gridStatus = gridStatus (gridSquare state.size * metersPerDp state.camera / 1000)
        , Shell.mapPercent = mapPercent state.downloads
        , Shell.advisories = advisoryText <$> Set.toList (active state `Set.difference` state.cleared)
        , Shell.scrolled = state.scrolled
        , Shell.position = if showsPosition state.mode then positionLines state.now state.tracking else Nothing
        , Shell.positionFreshness = freshness state.now state.tracking
        , Shell.review = do
            index <- reviewed state.mode
            reviewLines state.clock ((.place) <$> state.tracking.fix) Nothing index <$> Map.lookup index state.points
        }

-- | The user's points as the map shows them.
pointMarks :: State -> [Mark]
pointMarks state = marks (chromeInk state.hue) (foldMap Set.singleton (reviewed state.mode)) state.points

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
