-- | The app as one state machine: what it holds, and what each event makes of it.
module Chartta.App
    ( Model (..)
    , Scale (..)
    , Event (..)
    , Effect (..)
    , update
    , offLimits
    , closingKmh
    , timeToDestination
    ) where

import Chartta.Advisories (Advisory, activeAdvisories, shownAdvisories, stillCleared)
import Chartta.Geo (Place, distanceKm)
import Chartta.Map.Brightness (adjustBrightness)
import Chartta.Modes.Mode (Action (..), Centering (..), MapTap (..), Mode)
import Chartta.Modes.Mode qualified as Mode
import Chartta.Points.Waypoint (Waypoint, waypointNumbered)
import Chartta.Points.Waypoint qualified as Waypoint
import Chartta.Routes.Closing (Closing, closingAfter, closingSpeed, ete, initialClosing)
import Chartta.Routes.Closing qualified as Closing
import Chartta.Routes.Navigation (Navigation, arrive, destination)
import Chartta.Routes.Route (Routes, currentRoute, withRoute)
import Chartta.Store.Settings (Camera, Settings, offLimitsOf)
import Chartta.Tracking (Fix, Freshness (..), LocationEvent (..), Tracking, checkDue, checked, checking, freshness, track)
import Chartta.Tracking qualified as Tracking
import Chartta.Ui.Hue (adjustHue)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (isNothing)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Time (NominalDiffTime, UTCTime)

-- | Everything the app holds while it runs.
data Model = Model
    { mode :: Mode
    , waypoints :: [Waypoint]
    , routes :: Routes
    -- ^ Every route, as waypoint numbers in order, one of them current.
    , navigation :: Navigation
    -- ^ Where navigation stands along the current route.
    , closing :: Closing
    -- ^ The distances to navigation's destination, for its closing speed and ETE.
    , tracking :: Tracking
    -- ^ The phone's position as tracked.
    , cleared :: Set Advisory
    -- ^ The advisories the user cleared, while they stay in force.
    , brightness :: Double
    -- ^ How bright the map is drawn.
    , hue :: Double
    -- ^ The chrome's hue, in degrees.
    , camera :: Maybe Camera
    -- ^ Where the map's camera last came to rest, if it has.
    , scale :: Maybe Scale
    -- ^ The map's scale on the display, once known.
    , stored :: Settings
    -- ^ The settings as the store held them when the app opened.
    , notUnderstood :: Map Int (Set Text)
    -- ^ By waypoint number, the members of its saved document this build did not understand.
    , archive :: Text
    -- ^ The path of the map archive.
    }
    deriving stock (Eq, Show)

-- | The map's scale on the display.
data Scale = Scale
    { metersPerPixel :: Double
    -- ^ At the display's center.
    , width :: Double
    -- ^ The display's width, in logical pixels.
    , height :: Double
    -- ^ The display's height, in logical pixels.
    }
    deriving stock (Eq, Show)

-- | Something that happened, as the shell reports it.
data Event
    = -- | A soft key was pressed.
      Key Action
    | -- | The map was tapped at a place, on the mark of the waypoint with this number if on any.
      Tap Place (Maybe Int)
    | -- | A drag on the map boxed the waypoints with these numbers.
      Box (Set Int)
    | -- | The phone's location source reported.
      Location LocationEvent
    | -- | The clock moved on.
      Tick
    | -- | The answer to 'CheckFix'.
      Checked (Maybe Fix)
    | -- | The answer to 'Locate'.
      Located (Maybe Fix)
    | -- | The map's camera came to rest, outside a preview.
      CameraRest Camera
    | -- | The map's scale or the display's size changed.
      Scaled Scale
    | -- | A drag in the brightness menu, as a fraction of its whole range, brighter positive.
      DragBrightness Double
    | -- | A drag in the hue menu, as a fraction of the whole wheel.
      DragHue Double
    | -- | YES in POINT's DELETE.
      ConfirmDelete
    | -- | YES in the route menu's DELETE.
      ConfirmRouteDelete
    | -- | A press on the route window's slot at this position.
      RouteSlot Int
    | -- | A press on the route at this place in the route menu.
      RouteMenuPress Int
    | -- | A press on the expand key of the point menu's row for this waypoint.
      PointInfo Int
    | -- | A tap on the point menu's row for this waypoint, off its expand key.
      PointRow Int
    | -- | CLR in the EUFD strip.
      ClearAdvisories
    | -- | Text entered at a prompt.
      EnterText Text
    | -- | A choice taken at a prompt, by its place among the choices.
      Choose Int
    | -- | Nothing happened: the shell wants the screen.
      Look
    deriving stock (Eq, Show)

-- | Something only the device can do.
data Effect
    = -- | Turn the map so that north is at the top.
      FaceNorth
    | -- | Move the map's center to a place, zoom and orientation kept.
      CenterOn Place
    | -- | Ask the phone for a fix, to center the map on; answered by 'Located'.
      Locate
    | -- | Ask the phone for a fix, the regular ones having stopped; answered by 'Checked'.
      CheckFix
    deriving stock (Eq, Show)

-- | The actions that would change what the store holds in a form this build does not understand: a setting, or
-- the reviewed waypoint.
offLimits :: Model -> Set Action
offLimits model =
    offLimitsOf model.stored <> case Mode.reviewed model.mode of
        Just index | Map.member index model.notUnderstood -> Set.singleton TogglePointPrompt
        _ -> Set.empty

-- | How fast navigation's destination draws near, in km/h, if known.
closingKmh :: Model -> Maybe Double
closingKmh model
    | destination model.navigation (currentRoute model.routes) == model.closing.destination =
        closingSpeed model.closing
    | otherwise = Nothing

-- | The time to navigation's destination at the pace it has been closing, if known.
timeToDestination :: Model -> Maybe NominalDiffTime
timeToDestination model = do
    index <- destination model.navigation (currentRoute model.routes)
    target <- waypointNumbered model.waypoints index
    here <- model.tracking.here
    if Just target.index == model.closing.destination
        then ete (distanceKm here target.position) (closingKmh model)
        else Nothing

-- | What an event makes of the app, and what the device must do for it.
update
    :: UTCTime
    -- ^ Now.
    -> Event
    -> Model
    -> (Model, [Effect])
update now event model = case event of
    Look -> (model, [])
    Key action
        | Set.member action (offLimits model) -> (model, [])
        | action == ReverseRoute ->
            let (routes, navigation) = Mode.reverseRoute model.routes model.navigation
             in (model{routes, navigation}, [])
        | otherwise ->
            let (mode, effect) =
                    Mode.step
                        model.mode
                        action
                        route
                        (Mode.pointToReview model.navigation route model.waypoints)
                        (length model.waypoints)
             in (model{mode}, foldMap perform effect)
    Tap place touched -> (tap place touched, [])
    Box indexes -> (model{mode = Mode.selectForDelete model.mode indexes}, [])
    Location located ->
        follow (track model.tracking located now) (fixOf located) model
    Tick
        | checkDue model.tracking now -> (model{tracking = checking model.tracking}, [CheckFix])
        | otherwise -> (model, [])
    Checked found -> follow (checked model.tracking found now) found model
    Located found ->
        let (followed, effects) = case found of
                Just fix -> follow (track model.tracking (FixEvent fix) now) found model
                Nothing -> (model, [])
            place = case found of
                Just fix -> Just fix.place
                Nothing -> followed.tracking.here
         in (followed, effects <> foldMap (pure . CenterOn) place)
    CameraRest camera -> (model{camera = Just camera}, [])
    Scaled scale -> (model{scale = Just scale}, [])
    DragBrightness fraction -> (model{brightness = adjustBrightness model.brightness fraction}, [])
    DragHue fraction -> (model{hue = adjustHue model.hue fraction}, [])
    ConfirmDelete ->
        let (mode, waypoints, routes, navigation) =
                Mode.confirmDelete model.mode model.waypoints model.routes model.navigation
         in (model{mode, waypoints, routes, navigation}, [])
    ConfirmRouteDelete ->
        let (mode, routes, navigation) = Mode.confirmRouteDelete model.mode model.routes model.navigation
         in (model{mode, routes, navigation}, [])
    RouteSlot position ->
        let (mode, sequence', navigation) = Mode.pressRouteSlot model.mode route model.navigation position
         in (model{mode, routes = withRoute model.routes sequence', navigation}, [])
    RouteMenuPress index ->
        let (mode, routes, navigation) = Mode.pressRouteMenu model.mode model.routes model.navigation index
         in (model{mode, routes, navigation}, [])
    PointInfo index -> (model{mode = Mode.togglePointInfo model.mode index}, [])
    PointRow index ->
        ( model{mode = Mode.acquirePoint model.mode index}
        , foldMap (pure . CenterOn . (.position)) (waypointNumbered model.waypoints index)
        )
    ClearAdvisories ->
        ( model
            { cleared =
                model.cleared <> Set.fromList (shownAdvisories (activeAdvisories model.tracking) model.cleared)
            }
        , []
        )
    EnterText text ->
        let (mode, waypoints) = Mode.enterText model.mode model.waypoints text route
         in (model{mode, waypoints}, [])
    Choose choice ->
        let (mode, waypoints) = Mode.choose model.mode model.waypoints choice
         in (model{mode, waypoints}, [])
  where
    route = currentRoute model.routes

    perform effect = case effect of
        Mode.FaceNorth -> [FaceNorth]
        Mode.CenterOnPosition -> case (freshness model.tracking, model.tracking.here) of
            (Live, Just here) -> [CenterOn here]
            _ -> [Locate]

    tap place touched = case Mode.mapTap model.mode of
        Nothing -> model
        Just DropWaypoint ->
            let (mode, waypoints) = Mode.dropWaypoint model.mode model.waypoints place
             in model{mode, waypoints}
        Just ReviewWaypoint -> model{mode = Mode.review model.mode touched}
        Just PickOnRoute -> model{mode = Mode.pickOnRoute model.mode route model.navigation touched}
        Just LeaveRoute -> case touched of
            Nothing -> model
            Just index ->
                let (mode, sequence', navigation) = Mode.leaveRouteAt model.mode route model.navigation index
                 in model{mode, routes = withRoute model.routes sequence', navigation}
        Just DirectTo -> case touched of
            Nothing -> model
            Just index ->
                let (mode, navigation) = Mode.directTo model.mode model.navigation index
                 in model{mode, navigation}
        Just DrawPoint ->
            let (mode, waypoints, sequence') = Mode.drawPoint model.mode model.waypoints route place touched
             in model{mode, waypoints, routes = withRoute model.routes sequence'}

fixOf :: LocationEvent -> Maybe Fix
fixOf event = case event of
    FixEvent fix -> Just fix
    _ -> Nothing

-- | Takes a tracking as the tracked position: navigation and, while the map follows the position, the map
-- follow a move; the closing follows a fix; and the cleared advisories no longer in force are forgotten.
follow
    :: Tracking
    -- ^ The tracking to take.
    -> Maybe Fix
    -- ^ The fix that made it, if one did.
    -> Model
    -> (Model, [Effect])
follow next fix model =
    ( moved{tracking = next, cleared = stillCleared model.cleared (activeAdvisories next)}
    , effects
    )
  where
    route = currentRoute model.routes
    move = case next.here of
        Just to | next.lastFix /= model.tracking.lastFix -> Just to
        _ -> Nothing
    (moved, effects) = case move of
        Nothing -> (model, [])
        Just to ->
            let navigation = arrive model.navigation route model.waypoints model.tracking.here to
                target = waypointNumbered model.waypoints =<< destination navigation route
                closing = case (fix, target) of
                    (Nothing, _) -> model.closing
                    (Just at, Just point) ->
                        closingAfter model.closing (Just point.index) at.at (distanceKm to point.position)
                    (Just _, Nothing) -> initialClosing
                following =
                    (Mode.mapOf model.mode).centering == Following
                        && isNothing (Mode.routePreview model.mode model.routes model.waypoints)
             in (model{navigation, closing}, [CenterOn to | following])
