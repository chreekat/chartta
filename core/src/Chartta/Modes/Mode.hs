-- | The TSD page model as data: which mode the display is in, which soft keys that mode shows, and what a key press
-- does.
module Chartta.Modes.Mode
    ( MapOrientation (..)
    , Centering (..)
    , OpenMenu (..)
    , SubPage (..)
    , PointPrompt (..)
    , PointField (..)
    , RouteFormat (..)
    , RoutePage (..)
    , initialRoutePage
    , Mode (..)
    , MapPage (..)
    , initialMapPage
    , RouteSelect (..)
    , RouteMenu (..)
    , PointMenu (..)
    , mapOf
    , PresentPosition (..)
    , WaypointData (..)
    , Bezel (..)
    , Grid (..)
    , Action (..)
    , Effect (..)
    , KeyDisplay (..)
    , Opens (..)
    , SoftKeySpec (..)
    , pagingBack
    , pagingForward
    , pagingUp
    , pagingDown
    , centerMark
    , expandMark
    , SoftKeyLayout (..)
    , softKeys
    , step
    , Status (..)
    , status
    , pointToReview
    , WaypointStatus (..)
    , waypointStatus
    , presentPositionIn
    , presentPositionLines
    , MapTap (..)
    , mapTap
    , review
    , pickOnRoute
    , MapDrag (..)
    , mapDrag
    , selectForDelete
    , highlighted
    , reviewed
    , dropWaypoint
    , choose
    , enterText
    , confirmDelete
    , Underline (..)
    , RouteRow (..)
    , RouteWindow (..)
    , routeWindow
    , pressRouteSlot
    , directTo
    , leaveRouteAt
    , drawPoint
    , ListScroll (..)
    , listScroll
    , routeMenuColumns
    , MenuPage (..)
    , routeMenuPage
    , RouteStanding (..)
    , RouteColumn (..)
    , routeMenu
    , routeStats
    , routePreview
    , pressRouteMenu
    , confirmRouteDelete
    , reverseRoute
    , pointMenuRows
    , pointMenuPage
    , PointRow (..)
    , pointMenu
    , togglePointInfo
    , acquirePoint
    ) where

import Chartta.Geo (Place, distanceKm, latLonText, pathKm)
import Chartta.Numeric (fixed, padLeft, roundHalfAway)
import Chartta.Points.Review (reviewLines, routeReviewLines)
import Chartta.Points.Waypoint
    ( Waypoint (..)
    , addWaypoint
    , deleteWaypoint
    , indexLimit
    , indexNamed
    , indexText
    , indexTextOf
    , labelLimit
    , nameWaypoint
    , nextIndex
    , nextIndexText
    , retypeWaypoint
    , typeCode
    , typeText
    , waypointNumbered
    )
import Chartta.Routes.Navigation (Navigation (..), afterInsert, afterRemoval, destination, routeVia)
import Chartta.Routes.Route
    ( Routes (..)
    , currentRoute
    , insertIntoRoute
    , leaveRoute
    , leaving
    , routeNames
    , withCurrent
    , withRoute
    , withSequence
    )
import Chartta.Tracking (Freshness (..))
import Control.Applicative ((<|>))
import Data.List (sortOn, (!?))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Maybe (fromMaybe, isJust, listToMaybe, mapMaybe, maybeToList)
import Data.Ord (clamp)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (NominalDiffTime, TimeZone, UTCTime, diffUTCTime)

-- | How the map is turned.
data MapOrientation
    = -- | North at the top; the map never turns.
      NorthUp
    | -- | Turned by the user, by the rotation gesture.
      FreeOrientation
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | Whether the map follows the phone's position (the crosshairs), as the TSD's center mode keeps the map on the
-- aircraft, or the user moves it freely.
data Centering = FreeCentering | Following
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | The selection menu open over a side column, if any.
data OpenMenu
    = NoMenu
    | -- | ZOOM's: a drag in it zooms the map.
      ZoomMenu
    | -- | BRIGHT's: a drag in it sets the map's brightness.
      BrightnessMenu
    | -- | HUE's: a drag in it turns the chrome's hue.
      HueMenu
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | The sub-page shown over the map, as the TSD's bottom-row keys select.
data SubPage
    = -- | The map alone.
      NoSubPage
    | -- | The POINT sub-page: points on the map.
      PointSubPage
        (Maybe Int)
        -- ^ The index of the waypoint under review, if any.
        PointPrompt
    | -- | The POINT sub-page in DEL format: deleting a waypoint, or with MULTIPLE on, many.
      PointDelete
        (Maybe Int)
        -- ^ The index of the waypoint under review, the one YES deletes, if any.
        (Maybe (Set Int))
        -- ^ The indexes of the waypoints a drag selected, the ones YES deletes, while MULTIPLE, which the TSD
        -- lacks, is on; 'Nothing' while it is off.
    | -- | The POINT sub-page in ADD format: adding a waypoint.
      PointAdd
        (Maybe Int)
        -- ^ The index of the waypoint dropped and being described, if any.
        PointField
        -- ^ What of that waypoint is being prompted for.
    | -- | The POINT sub-page in EDIT format: changing a waypoint's type and label. The TSD's edits the label,
      -- coordinates and altitude, never the type.
      PointEdit
        (Maybe Int)
        -- ^ The index of the waypoint under review, the one TYPE> edits, if any.
        (Maybe PointField)
        -- ^ What of that waypoint is being prompted for, if anything.
    | -- | The SHOW sub-page: what the map shows.
      ShowSubPage
    | -- | The ROUTE sub-page: the route.
      RouteSubPage RoutePage
    deriving stock (Eq, Show)

-- | Whether POINT>'s prompt for a point is open.
data PointPrompt = NoPointPrompt | PromptingPoint
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What of a point a prompt asks for, in the order asked.
data PointField = TypeField | LabelField
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What the ROUTE sub-page's left keys have it doing.
data RouteFormat
    = -- | Reviewing the route.
      PlainFormat
    | -- | ADD: putting waypoints into the route.
      AddFormat
    | -- | DRAW: putting points on the route's end, one per tap.
      DrawFormat
    | -- | DEL: taking points out of the route.
      DeleteFormat
    | -- | DIR: setting a direct route to a point.
      DirectFormat
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | The ROUTE sub-page's state.
data RoutePage = RoutePage
    { format :: RouteFormat
    , reviewing :: Maybe Int
    -- ^ The index of the waypoint under review, if any; in ADD format, of the one chosen to add, unreviewed.
    , scroll :: Int
    -- ^ How many entries the route window is scrolled past, from the route's start; see 'routeWindow'.
    , prompt :: PointPrompt
    -- ^ Whether ADD format's POINT> prompt for a point to add is open.
    }
    deriving stock (Eq, Show)

-- | The ROUTE sub-page as it opens: reviewing the route, from its start, nothing under review.
initialRoutePage :: RoutePage
initialRoutePage = RoutePage{format = PlainFormat, reviewing = Nothing, scroll = 0, prompt = NoPointPrompt}

-- | A page in a format, its prompt closed and its review kept, but never into or out of ADD format, which chooses
-- only points off the route.
inFormat :: RouteFormat -> RoutePage -> RoutePage
inFormat format page =
    RoutePage
        { format
        , reviewing = if AddFormat `elem` [format, page.format] then Nothing else page.reviewing
        , scroll = page.scroll
        , prompt = NoPointPrompt
        }

-- | A page scrolled past a count of entries.
scrolledTo :: Int -> RoutePage -> RoutePage
scrolledTo scroll page = RoutePage{format = page.format, reviewing = page.reviewing, scroll, prompt = page.prompt}

-- | The display's mode (the TSD's page).
data Mode
    = -- | MAP: look at the map.
      MapMode MapPage
    | -- | RTM: the route menu, a page of its own over the map it returns to.
      RouteMenuMode RouteMenu
    | -- | PT MENU: the point menu, a page of its own over the map it returns to; the TSD's COORD sub-page, without
      -- its acquisition sources, search or other databases.
      PointMenuMode PointMenu
    deriving stock (Eq, Show)

-- | The map page's state.
data MapPage = MapPage
    { orientation :: MapOrientation
    , centering :: Centering
    , subPage :: SubPage
    , menu :: OpenMenu
    , presentPosition :: PresentPosition
    , waypointData :: WaypointData
    , bezel :: Bezel
    , grid :: Grid
    }
    deriving stock (Eq, Show)

-- | The map page as a fresh install opens on it: north up, moved freely, no sub-page or menu open, the frame and
-- the grid shown.
initialMapPage :: MapPage
initialMapPage =
    MapPage
        { orientation = NorthUp
        , centering = FreeCentering
        , subPage = NoSubPage
        , menu = NoMenu
        , presentPosition = PresentPositionHidden
        , waypointData = WaypointDataHidden
        , bezel = BezelShown
        , grid = GridShown
        }

-- | What a press on a route does in the route menu.
data RouteSelect
    = -- | NEW: makes it the current route.
      NewRoute
    | -- | DELETE: chooses it for YES to empty.
      DeleteRoute
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | The route menu's state.
data RouteMenu = RouteMenu
    { map :: MapPage
    -- ^ The map page the menu is over.
    , select :: RouteSelect
    , scroll :: Int
    -- ^ How many routes the menu is scrolled past; see 'routeMenu'.
    , deleting :: Maybe Int
    -- ^ The place of the route chosen in DELETE, awaiting YES or NO.
    }
    deriving stock (Eq, Show)

-- | The route menu as it opens over a map page: in NEW, from the first route, nothing chosen.
routeMenuOver :: MapPage -> RouteMenu
routeMenuOver page = RouteMenu{map = page, select = NewRoute, scroll = 0, deleting = Nothing}

-- | The point menu's state.
data PointMenu = PointMenu
    { map :: MapPage
    -- ^ The map page the menu is over.
    , scroll :: Int
    -- ^ How many waypoints the menu is scrolled past; see 'pointMenu'.
    , expanded :: Maybe Int
    -- ^ The index of the waypoint whose row is expanded, if any.
    }
    deriving stock (Eq, Show)

-- | The map a mode shows, or returns to.
mapOf :: Mode -> MapPage
mapOf = \case
    MapMode page -> page
    RouteMenuMode routes -> routes.map
    PointMenuMode points -> points.map

-- | Whether the present position window shows (POSITION).
data PresentPosition = PresentPositionHidden | PresentPositionShown
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | Whether the waypoint status window shows (SHOW's WAYPOINT DATA).
data WaypointData = WaypointDataShown | WaypointDataHidden
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | Whether the bezel's button lines and the control area's frame show (SHOW's FRAME).
data Bezel = BezelShown | BezelHidden
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | Whether the grid and its status window show (SHOW's GRID).
data Grid = GridShown | GridHidden
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What a soft key press, or the end of an effect, sends.
data Action
    = ToggleNorthUp
    | -- | The crosshairs.
      ToggleCenter
    | TogglePoint
    | ToggleAdd
    | OpenDelete
    | -- | NO in the DEL format's menu.
      AbortDelete
    | -- | MULTIPLE in the DEL format.
      ToggleMultipleDelete
    | ToggleRoute
    | -- | POSITION.
      TogglePresentPosition
    | -- | SHOW.
      ToggleShow
    | -- | WAYPOINT DATA on the SHOW sub-page.
      ToggleWaypointData
    | -- | FRAME on the SHOW sub-page.
      ToggleBezel
    | ToggleGrid
    | -- | POINT> on the POINT sub-page.
      TogglePointPrompt
    | -- | EDIT on the POINT sub-page.
      ToggleEdit
    | -- | TYPE> in EDIT format.
      EditType
    | -- | DEL on the ROUTE sub-page.
      ToggleRouteDelete
    | -- | DRAW on the ROUTE sub-page.
      ToggleRouteDraw
    | -- | DIR on the ROUTE sub-page.
      ToggleRouteDirect
    | -- | A swipe down the route window: toward the route's end.
      ScrollRouteForward
    | -- | A swipe up the route window: toward the route's start.
      ScrollRouteBack
    | -- | The route window's up arrow: to the next page, toward the END.
      PageRouteForward
    | -- | The route window's down arrow: to the previous page.
      PageRouteBack
    | -- | RTM on the ROUTE sub-page, and on the route menu.
      ToggleRouteMenu
    | -- | NEW in the route menu.
      SelectNewRoute
    | -- | DELETE in the route menu.
      SelectDeleteRoute
    | -- | NO in the route menu's DELETE.
      AbortRouteDelete
    | -- | REVERSE ROUTE in the route menu.
      ReverseRoute
    | -- | A swipe left across the route menu: toward the last route.
      ScrollRoutesForward
    | -- | A swipe right across the route menu: toward the first route.
      ScrollRoutesBack
    | -- | The route menu's forward arrow: to the next page.
      PageRoutesForward
    | -- | The route menu's back arrow: to the previous page.
      PageRoutesBack
    | -- | PT MENU on the POINT sub-page, and on the point menu.
      TogglePointMenu
    | -- | A swipe up the point menu: toward the last waypoint.
      ScrollPointsForward
    | -- | A swipe down the point menu: toward the first waypoint.
      ScrollPointsBack
    | -- | The point menu's forward arrow: to the next page.
      PagePointsForward
    | -- | The point menu's back arrow: to the previous page.
      PagePointsBack
    | OpenZoomMenu
    | OpenBrightnessMenu
    | OpenHueMenu
    | -- | A tap in the open selection menu.
      CloseMenu
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What a transition asks the shell to do to the map.
data Effect
    = -- | Turn the map so that north is at the top.
      FaceNorth
    | -- | Find the user's position and move the map's center there.
      CenterOnPosition
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | How a soft key's label is drawn (DESIGN.md, the model).
data KeyDisplay
    = Plain
    | -- | The option is on.
      Boxed
    | -- | The key's action is running.
      Inverse
    | -- | Boxed at partial intensity: the page the key opens has a page of its own open over it.
      Partial
    | -- | Barred beside its label: the key can't be pressed now.
      Disabled
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What pressing a key shows.
data Opens
    = -- | Nothing new: the key commands an action or sets an option.
      OpensNothing
    | -- | A sub-page.
      OpensSubPage
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | A soft key as a mode shows it, and what pressing it sends.
data SoftKeySpec = SoftKeySpec
    { label :: Text
    , opens :: Opens
    , display :: KeyDisplay
    , action :: Action
    }
    deriving stock (Eq, Show)

-- | The label of the paging key toward the start, drawn as the MPD's hollow arrow.
pagingBack :: Text
pagingBack = "⇦"

-- | The label of the paging key toward the end, drawn as the MPD's hollow arrow.
pagingForward :: Text
pagingForward = "⇨"

-- | A paging key's label, drawn as the MPD's hollow arrow pointing up.
pagingUp :: Text
pagingUp = "⇧"

-- | A paging key's label, drawn as the MPD's hollow arrow pointing down.
pagingDown :: Text
pagingDown = "⇩"

-- | The centering key's label, drawn as crosshairs.
centerMark :: Text
centerMark = "⌖"

-- | The point menu's expand key's label, drawn as a short paging arrow pointing left.
expandMark :: Text
expandMark = "◁"

-- | A mode's soft keys; 'Nothing' where a slot is empty.
data SoftKeyLayout = SoftKeyLayout
    { top :: [Maybe SoftKeySpec]
    -- ^ The top row's four slots, left to right.
    , left :: [Maybe SoftKeySpec]
    -- ^ The left column's slots, top down.
    , right :: [Maybe SoftKeySpec]
    -- ^ The right column's slots, top down.
    , bottom :: [Maybe SoftKeySpec]
    -- ^ The bottom row's four slots, left to right.
    }
    deriving stock (Eq, Show)

-- | The soft keys of a mode, those sending an action off limits disabled.
softKeys
    :: Mode
    -> [Waypoint]
    -> Set Action
    -- ^ The actions off limits.
    -> SoftKeyLayout
softKeys mode waypoints offLimits =
    SoftKeyLayout
        { top = keys layout.top
        , left = keys layout.left
        , right = keys layout.right
        , bottom = keys layout.bottom
        }
  where
    layout = case mode of
        MapMode page -> mapKeys page waypoints
        RouteMenuMode _ -> routeMenuKeys
        PointMenuMode _ -> pointMenuKeys
    keys = fmap (fmap disable)
    disable spec
        | spec.action `Set.member` offLimits =
            SoftKeySpec{label = spec.label, opens = spec.opens, display = Disabled, action = spec.action}
        | otherwise = spec

-- | A key that commands an action or sets an option, in its slot.
key :: Text -> KeyDisplay -> Action -> Maybe SoftKeySpec
key label display action = Just SoftKeySpec{label, opens = OpensNothing, display, action}

-- | A key that opens a sub-page, in its slot.
subPageKey :: Text -> KeyDisplay -> Action -> Maybe SoftKeySpec
subPageKey label display action = Just SoftKeySpec{label, opens = OpensSubPage, display, action}

-- | How an option's key is drawn: boxed while the option is on.
boxedIf :: Bool -> KeyDisplay
boxedIf on = if on then Boxed else Plain

-- | Whether a sub-page is the POINT sub-page, in any of its formats.
isPointPage :: SubPage -> Bool
isPointPage = \case
    PointSubPage _ _ -> True
    PointAdd _ _ -> True
    PointDelete _ _ -> True
    PointEdit _ _ -> True
    NoSubPage -> False
    ShowSubPage -> False
    RouteSubPage _ -> False

-- | The map page's soft keys.
mapKeys :: MapPage -> [Waypoint] -> SoftKeyLayout
mapKeys page waypoints =
    SoftKeyLayout
        { top = [Nothing, Nothing, Nothing, Nothing]
        , left = case (page.menu, page.subPage) of
            -- The brightness and hue bars take the left column.
            (BrightnessMenu, _) -> []
            (HueMenu, _) -> []
            (_, PointDelete _ many) ->
                [Nothing, Nothing, Nothing, Nothing, key "MULTIPLE" (boxedIf (isJust many)) ToggleMultipleDelete]
            _ -> first : rest
        , right = case (page.menu, page.subPage) of
            (ZoomMenu, _) -> []
            -- The route window takes R2 to R5; see routeWindow.
            (_, RouteSubPage _) ->
                [ key pagingUp Plain PageRouteForward
                , Nothing
                , Nothing
                , Nothing
                , Nothing
                , key pagingDown Plain PageRouteBack
                ]
            _ ->
                [ key "N-UP" (boxedIf (page.orientation == NorthUp)) ToggleNorthUp
                , key centerMark (boxedIf (page.centering == Following)) ToggleCenter
                , key "ZOOM" Plain OpenZoomMenu
                ]
        , bottom =
            [ Nothing
            , subPageKey "POINT" (boxedIf (isPointPage page.subPage)) TogglePoint
            , subPageKey "ROUTE" (boxedIf onRoute) ToggleRoute
            , case page.subPage of
                RouteSubPage _ -> subPageKey "RT MENU" Plain ToggleRouteMenu
                NoSubPage -> Nothing
                ShowSubPage -> Nothing
                _ -> subPageKey "PT MENU" Plain TogglePointMenu
            ]
        }
  where
    onRoute = case page.subPage of
        RouteSubPage _ -> True
        _ -> False
    first = case page.subPage of
        PointSubPage reviewing prompt -> pointKey reviewing prompt
        RouteSubPage RoutePage{format = AddFormat, reviewing, prompt} -> pointKey reviewing prompt
        PointEdit reviewing field ->
            -- The reviewed point's type under the key's name.
            key
                (maybe "TYPE>" (\w -> "TYPE>\n" <> typeText w.pointType) (reviewing >>= waypointNumbered waypoints))
                (boxedIf (isJust field))
                EditType
        PointAdd _ _ -> Nothing
        PointDelete _ _ -> Nothing
        NoSubPage -> showKey
        ShowSubPage -> showKey
        RouteSubPage _ -> showKey
    -- The reviewed or chosen point under the key's name, as on the TSD.
    pointKey reviewing prompt =
        key
            (maybe "POINT>" (\index -> "POINT>\n" <> indexTextOf index) reviewing)
            (boxedIf (prompt == PromptingPoint))
            TogglePointPrompt
    showKey = subPageKey "SHOW" (boxedIf (page.subPage == ShowSubPage)) ToggleShow
    rest = case page.subPage of
        NoSubPage -> positionKeys
        PointDelete _ _ -> positionKeys
        ShowSubPage ->
            [ key "BRIGHT" Plain OpenBrightnessMenu
            , key "FRAME" (boxedIf (page.bezel == BezelShown)) ToggleBezel
            , -- The TSD keeps it at T5 of its MAP sub-page.
              key "GRID" (boxedIf (page.grid == GridShown)) ToggleGrid
            , key "WAYPOINT DATA" (boxedIf (page.waypointData == WaypointDataShown)) ToggleWaypointData
            , key "HUE" Plain OpenHueMenu
            ]
        RouteSubPage RoutePage{format} ->
            [ key "ADD" (boxedIf (format == AddFormat)) ToggleAdd
            , key "DRAW" (boxedIf (format == DrawFormat)) ToggleRouteDraw
            , key "DEL" (boxedIf (format == DeleteFormat)) ToggleRouteDelete
            , key "DIR" (boxedIf (format == DirectFormat)) ToggleRouteDirect
            ]
        PointSubPage _ _ ->
            [ key "ADD" Plain ToggleAdd
            , key "EDIT" Plain ToggleEdit
            , key "DEL" Plain OpenDelete
            , Nothing
            ]
        PointEdit _ _ -> [Nothing, key "EDIT" Boxed ToggleEdit, Nothing, Nothing]
        PointAdd _ _ -> [key "ADD" Boxed ToggleAdd, Nothing, Nothing, Nothing]
    positionKeys =
        [ key "POSITION" (boxedIf (page.presentPosition == PresentPositionShown)) TogglePresentPosition
        , Nothing
        , Nothing
        , Nothing
        ]

-- | The route menu's soft keys. NEW and DELETE are a selection menu, not keys; see 'routeMenu'.
routeMenuKeys :: SoftKeyLayout
routeMenuKeys =
    SoftKeyLayout
        { top = [Nothing, Nothing, Nothing, Nothing]
        , left = []
        , right = [Nothing, Nothing, Nothing, Nothing, key "REVERSE\nROUTE" Plain ReverseRoute]
        , bottom =
            [ key pagingBack Plain PageRoutesBack
            , key pagingForward Plain PageRoutesForward
            , subPageKey "ROUTE" Partial ToggleRoute
            , subPageKey "RT MENU" Boxed ToggleRouteMenu
            ]
        }

-- | The point menu's soft keys. The rows' expand keys are drawn with their rows; see 'pointMenu'.
pointMenuKeys :: SoftKeyLayout
pointMenuKeys =
    SoftKeyLayout
        { top = [key pagingBack Plain PagePointsBack, key pagingForward Plain PagePointsForward, Nothing, Nothing]
        , left = []
        , right = []
        , bottom =
            [ Nothing
            , subPageKey "POINT" Partial TogglePoint
            , Nothing
            , subPageKey "PT MENU" Boxed TogglePointMenu
            ]
        }

-- | The mode after an action, and what the map must do for it. Changing page or sub-page closes an open selection
-- menu.
step
    :: Mode
    -> Action
    -> [Int]
    -- ^ The route.
    -> Maybe Int
    -- ^ The waypoint POINT opens reviewing, if any.
    -> Int
    -- ^ How many waypoints there are.
    -> (Mode, Maybe Effect)
step mode action route toReview points =
    (if samePage mode next then next else menuClosed next, effect)
  where
    (next, effect) = stepWithin mode action route toReview points

-- | Whether two modes show the same page and sub-page.
samePage :: Mode -> Mode -> Bool
samePage a b =
    sameMode && sameSubPage
  where
    sameMode = case (a, b) of
        (MapMode _, MapMode _) -> True
        (RouteMenuMode _, RouteMenuMode _) -> True
        (PointMenuMode _, PointMenuMode _) -> True
        _ -> False
    sameSubPage = case ((mapOf a).subPage, (mapOf b).subPage) of
        (NoSubPage, NoSubPage) -> True
        (PointSubPage _ _, PointSubPage _ _) -> True
        (PointDelete _ _, PointDelete _ _) -> True
        (PointAdd _ _, PointAdd _ _) -> True
        (PointEdit _ _, PointEdit _ _) -> True
        (ShowSubPage, ShowSubPage) -> True
        (RouteSubPage _, RouteSubPage _) -> True
        _ -> False

-- | A mode with no selection menu open.
menuClosed :: Mode -> Mode
menuClosed = \case
    MapMode page -> MapMode page{menu = NoMenu}
    RouteMenuMode routes ->
        RouteMenuMode
            RouteMenu
                { map = (routes.map){menu = NoMenu}
                , select = routes.select
                , scroll = routes.scroll
                , deleting = routes.deleting
                }
    PointMenuMode points ->
        PointMenuMode PointMenu{map = (points.map){menu = NoMenu}, scroll = points.scroll, expanded = points.expanded}

-- | The mode after an action, whatever selection menu is open.
stepWithin :: Mode -> Action -> [Int] -> Maybe Int -> Int -> (Mode, Maybe Effect)
stepWithin mode action route toReview points = case (mode, action) of
    (MapMode page, TogglePointMenu)
        | isPointPage page.subPage -> (PointMenuMode PointMenu{map = page, scroll = 0, expanded = Nothing}, Nothing)
    (PointMenuMode menu, TogglePointMenu) -> onMap (menu.map){subPage = PointSubPage Nothing NoPointPrompt}
    (PointMenuMode menu, TogglePoint) -> onMap (menu.map){subPage = NoSubPage}
    (PointMenuMode menu, PagePointsForward) ->
        pointsAt menu (min (nextPage pointMenuRows menu.scroll) (lastPointPage points))
    (PointMenuMode menu, PagePointsBack) -> pointsAt menu (previousPage pointMenuRows menu.scroll)
    (PointMenuMode menu, ScrollPointsForward) -> pointsAt menu (clamp (0, lastPointPage points) (menu.scroll + 1))
    (PointMenuMode menu, ScrollPointsBack) -> pointsAt menu (clamp (0, lastPointPage points) (menu.scroll - 1))
    (MapMode page@MapPage{subPage = ShowSubPage}, ToggleShow) -> onMap page{subPage = NoSubPage}
    (MapMode page, ToggleShow) -> onMap page{subPage = ShowSubPage}
    (MapMode page, ToggleWaypointData) ->
        onMap
            page
                { waypointData = case page.waypointData of
                    WaypointDataShown -> WaypointDataHidden
                    WaypointDataHidden -> WaypointDataShown
                }
    (MapMode page, ToggleGrid) ->
        onMap
            page
                { grid = case page.grid of
                    GridShown -> GridHidden
                    GridHidden -> GridShown
                }
    (MapMode page, ToggleBezel) ->
        onMap
            page
                { bezel = case page.bezel of
                    BezelShown -> BezelHidden
                    BezelHidden -> BezelShown
                }
    (MapMode page@MapPage{subPage = RouteSubPage _}, ToggleRouteMenu) -> (RouteMenuMode (routeMenuOver page), Nothing)
    (RouteMenuMode menu, ToggleRouteMenu) -> onMap (menu.map){subPage = RouteSubPage initialRoutePage}
    (RouteMenuMode menu, ToggleRoute) -> onMap (menu.map){subPage = NoSubPage}
    (RouteMenuMode menu, SelectNewRoute) -> routesWith menu NewRoute menu.scroll
    (RouteMenuMode menu, AbortRouteDelete) -> (RouteMenuMode (renewed menu), Nothing)
    (RouteMenuMode menu, PageRoutesForward) ->
        routesWith menu menu.select (min (nextPage routeMenuColumns menu.scroll) lastRouteScroll)
    (RouteMenuMode menu, PageRoutesBack) -> routesWith menu menu.select (previousPage routeMenuColumns menu.scroll)
    (RouteMenuMode menu, SelectDeleteRoute) -> routesWith menu DeleteRoute menu.scroll
    (RouteMenuMode menu, ScrollRoutesForward) ->
        routesWith menu menu.select (clamp (0, lastRouteScroll) (menu.scroll + 1))
    (RouteMenuMode menu, ScrollRoutesBack) ->
        routesWith menu menu.select (clamp (0, lastRouteScroll) (menu.scroll - 1))
    (MapMode page, TogglePresentPosition) ->
        onMap
            page
                { presentPosition = case page.presentPosition of
                    PresentPositionHidden -> PresentPositionShown
                    PresentPositionShown -> PresentPositionHidden
                }
    (MapMode page, ToggleNorthUp) -> case page.orientation of
        FreeOrientation -> (MapMode page{orientation = NorthUp}, Just FaceNorth)
        NorthUp -> onMap page{orientation = FreeOrientation}
    (MapMode page, ToggleCenter) -> case page.centering of
        FreeCentering -> (MapMode page{centering = Following}, Just CenterOnPosition)
        Following -> onMap page{centering = FreeCentering}
    (MapMode page, TogglePoint)
        | isPointPage page.subPage -> onMap page{subPage = NoSubPage}
        | otherwise -> onMap page{subPage = PointSubPage toReview NoPointPrompt}
    (MapMode page@MapPage{subPage = RouteSubPage _}, ToggleRoute) -> onMap page{subPage = NoSubPage}
    (MapMode page, ToggleRoute) -> onMap page{subPage = RouteSubPage initialRoutePage}
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ToggleAdd) ->
        onRoute page $ case routePage.format of
            AddFormat -> inFormat PlainFormat routePage
            _ -> withEnd (inFormat AddFormat routePage) routePage route
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ToggleRouteDelete) ->
        onRoute page (formatToggled DeleteFormat routePage)
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ToggleRouteDraw) ->
        onRoute page $ case routePage.format of
            DrawFormat -> inFormat PlainFormat routePage
            -- Taps in DRAW format never review, so none is kept.
            _ -> RoutePage{format = DrawFormat, reviewing = Nothing, scroll = routePage.scroll, prompt = NoPointPrompt}
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ToggleRouteDirect) ->
        onRoute page (formatToggled DirectFormat routePage)
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, PageRouteForward) ->
        onRoute page (scrolledTo (min (nextPage windowSlots (scrollOf routePage route)) (maxScroll route)) routePage)
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, PageRouteBack) ->
        onRoute page (scrolledTo (previousPage windowSlots (scrollOf routePage route)) routePage)
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ScrollRouteForward) ->
        onRoute page (scrolledTo (clamp (0, maxScroll route) (scrollOf routePage route + 1)) routePage)
    (MapMode page@MapPage{subPage = RouteSubPage routePage}, ScrollRouteBack) ->
        onRoute page (scrolledTo (clamp (0, maxScroll route) (scrollOf routePage route - 1)) routePage)
    (MapMode page@MapPage{subPage = PointSubPage reviewing prompt}, TogglePointPrompt) ->
        onMap page{subPage = PointSubPage reviewing (promptToggled prompt)}
    (MapMode page@MapPage{subPage = RouteSubPage routePage@RoutePage{format = AddFormat}}, TogglePointPrompt) ->
        onRoute
            page
            RoutePage
                { format = routePage.format
                , reviewing = routePage.reviewing
                , scroll = routePage.scroll
                , prompt = promptToggled routePage.prompt
                }
    (MapMode page@MapPage{subPage = PointSubPage reviewing _}, ToggleEdit) ->
        onMap page{subPage = PointEdit reviewing Nothing}
    (MapMode page@MapPage{subPage = PointEdit reviewing _}, ToggleEdit) ->
        onMap page{subPage = PointSubPage reviewing NoPointPrompt}
    (MapMode page@MapPage{subPage = PointEdit (Just index) field}, EditType) ->
        onMap page{subPage = PointEdit (Just index) (maybe (Just TypeField) (const Nothing) field)}
    (MapMode page@MapPage{subPage = PointSubPage _ _}, ToggleAdd) -> onMap page{subPage = PointAdd Nothing TypeField}
    (MapMode page@MapPage{subPage = PointAdd _ _}, ToggleAdd) ->
        onMap page{subPage = PointSubPage Nothing NoPointPrompt}
    (MapMode page@MapPage{subPage = PointSubPage reviewing _}, OpenDelete) ->
        onMap page{subPage = PointDelete reviewing Nothing}
    (MapMode page@MapPage{subPage = PointDelete reviewing _}, AbortDelete) ->
        onMap page{subPage = PointSubPage reviewing NoPointPrompt}
    (MapMode page@MapPage{subPage = PointDelete _ many}, ToggleMultipleDelete) ->
        onMap page{subPage = PointDelete Nothing (maybe (Just Set.empty) (const Nothing) many)}
    (MapMode page, OpenZoomMenu) -> onMap page{menu = ZoomMenu}
    (MapMode page, OpenBrightnessMenu) -> onMap page{menu = BrightnessMenu}
    (MapMode page, OpenHueMenu) -> onMap page{menu = HueMenu}
    (MapMode page, CloseMenu) -> onMap page{menu = NoMenu}
    -- The key is not shown in this mode.
    _ -> (mode, Nothing)
  where
    onMap page = (MapMode page, Nothing)
    onRoute :: MapPage -> RoutePage -> (Mode, Maybe Effect)
    onRoute page routePage = onMap page{subPage = RouteSubPage routePage}
    pointsAt :: PointMenu -> Int -> (Mode, Maybe Effect)
    pointsAt menu scroll = (PointMenuMode PointMenu{map = menu.map, scroll, expanded = menu.expanded}, Nothing)
    routesWith :: RouteMenu -> RouteSelect -> Int -> (Mode, Maybe Effect)
    routesWith menu select scroll =
        (RouteMenuMode RouteMenu{map = menu.map, select, scroll, deleting = menu.deleting}, Nothing)
    formatToggled format routePage = inFormat (if routePage.format == format then PlainFormat else format) routePage
    promptToggled = \case
        NoPointPrompt -> PromptingPoint
        PromptingPoint -> NoPointPrompt

-- | The scroll of the page after the one a scroll is in, for pages of a size.
nextPage
    :: Int
    -- ^ The page size.
    -> Int
    -> Int
nextPage size scroll = (scroll `quot` size + 1) * size

-- | The scroll of the page start before a scroll, for pages of a size; the first page's at the least.
previousPage
    :: Int
    -- ^ The page size.
    -> Int
    -> Int
previousPage size scroll = max 0 (((scroll - 1) `quot` size) * size)

-- | A route menu back in NEW, nothing chosen.
renewed :: RouteMenu -> RouteMenu
renewed menu = RouteMenu{map = menu.map, select = NewRoute, scroll = menu.scroll, deleting = Nothing}

-- | What the status window shows.
data Status
    = -- | A line of text.
      StatusLine Text
    | -- | A waypoint's review, as text: information over the map rather than on it.
      PointReview Text
    | -- | A prompt to choose one of some choices, listed above the prompt; see 'choose'.
      ChoicePrompt
        Text
        -- ^ The prompt.
        [Text]
        -- ^ The choices.
    | -- | A prompt for text: the prompt before a field for uppercase characters; see 'enterText'.
      TextPrompt
        Text
        -- ^ The prompt.
        Int
        -- ^ The most characters the field takes.
        Text
        -- ^ What the field holds at first.
    deriving stock (Eq, Show)

-- | The status window in a mode; 'Nothing' when the window is not shown.
status
    :: TimeZone
    -- ^ The zone whose clock a review's ETA is read on.
    -> Mode
    -> [Waypoint]
    -- ^ The waypoints on the map.
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> UTCTime
    -- ^ Now.
    -> [Int]
    -- ^ The route.
    -> Navigation
    -> Maybe Status
status zone mode waypoints here date route navigation = case mode of
    MapMode page -> case page.subPage of
        PointSubPage _ PromptingPoint -> Just pointPrompt
        RouteSubPage RoutePage{prompt = PromptingPoint} -> Just pointPrompt
        PointEdit (Just index) (Just field) -> fieldPrompt field <$> waypointNumbered waypoints index
        -- ADD format's point to add is chosen, not reviewed.
        RouteSubPage RoutePage{format = AddFormat} -> Nothing
        RouteSubPage RoutePage{reviewing = Just index} ->
            reviewOf index $ \waypoint ->
                routeReviewLines zone waypoint here date (routeVia navigation route waypoints index)
        RouteSubPage RoutePage{format = DrawFormat} -> Just upcoming
        RouteSubPage _ -> Nothing
        PointSubPage (Just index) _ -> fullReview index
        PointDelete (Just index) _ -> fullReview index
        PointEdit (Just index) Nothing -> fullReview index
        PointAdd (Just index) field -> fieldPrompt field <$> waypointNumbered waypoints index
        PointAdd Nothing _ -> Just upcoming
        PointSubPage Nothing _ -> Nothing
        PointDelete Nothing _ -> Nothing
        PointEdit Nothing _ -> Nothing
        NoSubPage -> Nothing
        ShowSubPage -> Nothing
    RouteMenuMode _ -> Nothing
    PointMenuMode _ -> Nothing
  where
    pointPrompt = TextPrompt "POINT:" indexLimit ""
    reviewOf index linesOf = PointReview . Text.intercalate "\n" . linesOf <$> waypointNumbered waypoints index
    fullReview index = reviewOf index (\waypoint -> reviewLines zone waypoint here date)
    upcoming = StatusLine (nextIndexText waypoints)

-- | The prompt for a field of a waypoint, holding what it has now.
fieldPrompt :: PointField -> Waypoint -> Status
fieldPrompt field waypoint = case field of
    TypeField -> ChoicePrompt (indexText waypoint <> " TYPE:") (map typeText [minBound ..])
    LabelField -> TextPrompt (indexText waypoint <> " LABEL:") labelLimit (fromMaybe "" waypoint.label)

-- | The waypoint POINT opens reviewing: the one navigation heads to along a route, or else the lowest-numbered
-- one; none without waypoints.
pointToReview
    :: Navigation
    -> [Int]
    -- ^ The route.
    -> [Waypoint]
    -> Maybe Int
pointToReview navigation route waypoints =
    ((.index) <$> (destination navigation route >>= waypointNumbered waypoints))
        <|> (minimum <$> NonEmpty.nonEmpty (map (.index) waypoints))

-- | What the waypoint status window shows; both blank without a destination.
data WaypointStatus = WaypointStatus
    { indexText :: Text
    -- ^ The index of the point navigation heads to.
    , distance :: Maybe Double
    -- ^ The point's distance from the phone, in kilometers, if the phone's position is known.
    }
    deriving stock (Eq, Show)

-- | The waypoint status window in a mode: on the main page and the SHOW sub-page, while WAYPOINT DATA is on, the
-- point navigation heads to along a route and its distance; 'Nothing' when the window is not shown.
waypointStatus
    :: Mode
    -> Navigation
    -> [Int]
    -- ^ The route.
    -> [Waypoint]
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> Maybe WaypointStatus
waypointStatus mode navigation route waypoints here = case mode of
    MapMode MapPage{subPage, waypointData = WaypointDataShown} | onMainOrShow subPage -> Just $
        case destination navigation route >>= waypointNumbered waypoints of
            Just target ->
                WaypointStatus
                    { indexText = indexText target
                    , distance = (`distanceKm` target.position) <$> here
                    }
            Nothing -> WaypointStatus{indexText = "", distance = Nothing}
    _ -> Nothing

-- | Whether a sub-page is none, the main page showing, or SHOW.
onMainOrShow :: SubPage -> Bool
onMainOrShow = \case
    NoSubPage -> True
    ShowSubPage -> True
    _ -> False

-- | Whether a mode shows the present position: POSITION on, on the main page or the SHOW sub-page.
presentPositionIn :: Mode -> PresentPosition
presentPositionIn = \case
    MapMode MapPage{subPage, presentPosition = PresentPositionShown} | onMainOrShow subPage -> PresentPositionShown
    _ -> PresentPositionHidden

-- | The present position window's width, in characters.
presentPositionWidth :: Int
presentPositionWidth = 31

-- | The present position window's two lines for the phone, laid out in the TSD's columns, while a mode shows the
-- present position; 'Nothing' otherwise or without a fix. While the position is 'Live', it gives the fix's
-- accuracy; once 'Stale', how long ago the last fix was. Columns for data not kept yet stay blank.
presentPositionLines
    :: Mode
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> Maybe Double
    -- ^ The fix's accuracy, the radius in meters it is likely within, if known.
    -> Freshness
    -> Maybe UTCTime
    -- ^ When the last fix came, if one did.
    -> UTCTime
    -- ^ Now.
    -> Maybe [Text]
presentPositionLines mode here accuracyM freshness lastFix now = case (presentPositionIn mode, here) of
    (PresentPositionShown, Just place) ->
        Just
            [ -- Datum and MGRS; the fix's accuracy, or its age.
              padLeft presentPositionWidth ' ' $ case (freshness, accuracyM, lastFix) of
                (Live, Just meters, _) -> accuracyText meters
                (Stale, _, Just at) -> "LAST " <> ageText (diffUTCTime now at)
                _ -> ""
            , -- Latitude and longitude; altitude.
              Text.justifyLeft presentPositionWidth ' ' (latLonText place)
            ]
    _ -> Nothing

-- | Meters of accuracy, as ±, in meters or, from a kilometer, in tenths of one.
accuracyText :: Double -> Text
accuracyText meters
    | meters < 999.5 = "±" <> Text.pack (show (roundHalfAway meters)) <> "M"
    | otherwise = "±" <> fixed 1 (meters / 1000) <> "KM"

-- | An age in its largest whole unit: seconds, minutes or hours.
ageText :: NominalDiffTime -> Text
ageText age
    | hours > 0 = digits hours <> " H"
    | minutes > 0 = digits minutes <> " MIN"
    | otherwise = digits seconds <> " S"
  where
    seconds = truncate age :: Int
    minutes = seconds `quot` 60
    hours = seconds `quot` 3600
    digits = Text.pack . show

-- | What a tap on the map does.
data MapTap
    = -- | Drops a waypoint where it touched.
      DropWaypoint
    | -- | Reviews the waypoint it touched; stops reviewing when it touches none.
      ReviewWaypoint
    | -- | As 'ReviewWaypoint', but only for a waypoint the ROUTE sub-page can choose; see 'pickOnRoute'.
      PickOnRoute
    | -- | Takes the waypoint it touched out of the route.
      LeaveRoute
    | -- | Sets a direct route to the waypoint it touched.
      DirectTo
    | -- | Puts the waypoint it touched, or else a new one where it touched, on the route's end.
      DrawPoint
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What a tap on the map does in a mode, if anything.
mapTap :: Mode -> Maybe MapTap
mapTap = \case
    MapMode page -> case page.subPage of
        PointAdd Nothing _ -> Just DropWaypoint
        PointAdd (Just _) _ -> Nothing
        PointDelete _ (Just _) -> Nothing
        PointSubPage _ _ -> Just ReviewWaypoint
        PointDelete _ Nothing -> Just ReviewWaypoint
        PointEdit _ Nothing -> Just ReviewWaypoint
        PointEdit _ (Just _) -> Nothing
        RouteSubPage RoutePage{format = DeleteFormat} -> Just LeaveRoute
        RouteSubPage RoutePage{format = DirectFormat} -> Just DirectTo
        RouteSubPage RoutePage{format = DrawFormat} -> Just DrawPoint
        RouteSubPage _ -> Just PickOnRoute
        NoSubPage -> Nothing
        ShowSubPage -> Nothing
    RouteMenuMode _ -> Nothing
    PointMenuMode _ -> Nothing

-- | A mode after a tap on a waypoint, or clear of every waypoint: reviewing it, or none if it was already under
-- review.
review
    :: Mode
    -> Maybe Int
    -- ^ The index of the waypoint tapped, if one was.
    -> Mode
review mode index = case mode of
    MapMode page -> case page.subPage of
        PointSubPage reviewing _ -> MapMode page{subPage = PointSubPage (next reviewing) NoPointPrompt}
        PointDelete reviewing _ -> MapMode page{subPage = PointDelete (next reviewing) Nothing}
        PointEdit reviewing Nothing -> MapMode page{subPage = PointEdit (next reviewing) Nothing}
        RouteSubPage routePage ->
            MapMode
                page
                    { subPage =
                        RouteSubPage
                            RoutePage
                                { format = routePage.format
                                , reviewing = next routePage.reviewing
                                , scroll = routePage.scroll
                                , prompt = routePage.prompt
                                }
                    }
        _ -> mode
    _ -> mode
  where
    next reviewing = if index == reviewing then Nothing else index

-- | A mode after a tap on the ROUTE sub-page on a waypoint, or clear of every waypoint, as 'review' does, but
-- only for the waypoints it can choose: in ADD format, those off the route, the one chosen being the one to add;
-- otherwise those on it, and the point of a direct route.
pickOnRoute
    :: Mode
    -> [Int]
    -- ^ The route.
    -> Navigation
    -> Maybe Int
    -- ^ The index of the waypoint tapped, if one was.
    -> Mode
pickOnRoute mode route navigation tapped = case (mode, tapped) of
    (_, Nothing) -> review mode tapped
    (MapMode MapPage{subPage = RouteSubPage RoutePage{format = AddFormat}}, Just index)
        | index `elem` route -> mode
        | otherwise -> review mode tapped
    (_, Just index)
        | index `elem` route || tapped == navigation.direct -> review mode tapped
        | otherwise -> mode

-- | What a one-finger drag on the map does.
data MapDrag
    = -- | Moves the map: pans it, or under the crosshairs turns it.
      Move
    | -- | Draws a box from where it starts to where it ends, selecting the waypoints in it; see
      -- 'selectForDelete'.
      Select
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What a one-finger drag on the map does in a mode.
mapDrag :: Mode -> MapDrag
mapDrag = \case
    MapMode MapPage{subPage = PointDelete _ (Just _)} -> Select
    _ -> Move

-- | A mode with some waypoints, those a drag boxed, selected for YES to delete, in place of those selected
-- before; unchanged outside MULTIPLE.
selectForDelete
    :: Mode
    -> Set Int
    -- ^ The waypoints' indexes.
    -> Mode
selectForDelete mode indexes = case mode of
    MapMode page@MapPage{subPage = PointDelete _ (Just _)} -> MapMode page{subPage = PointDelete Nothing (Just indexes)}
    _ -> mode

-- | The waypoints whose labels a mode highlights: those selected in MULTIPLE, or else the one under review.
highlighted :: Mode -> Set Int
highlighted mode = case mode of
    MapMode MapPage{subPage = PointDelete _ (Just many)} -> many
    _ -> Set.fromList (maybeToList (reviewed mode))

-- | The index of the waypoint under review in a mode, if any.
reviewed :: Mode -> Maybe Int
reviewed = \case
    MapMode page -> case page.subPage of
        PointSubPage reviewing _ -> reviewing
        PointDelete reviewing _ -> reviewing
        PointEdit reviewing _ -> reviewing
        RouteSubPage routePage -> routePage.reviewing
        _ -> Nothing
    _ -> Nothing

-- | The waypoints with a new one at a place, and the mode prompting for its type.
dropWaypoint :: Mode -> [Waypoint] -> Place -> (Mode, [Waypoint])
dropWaypoint mode waypoints position = case mode of
    MapMode page ->
        ( MapMode page{subPage = PointAdd (Just (nextIndex waypoints)) TypeField}
        , addWaypoint waypoints position
        )
    RouteMenuMode _ -> (mode, waypoints)
    PointMenuMode _ -> (mode, waypoints)

-- | One of a mode's choices taken: at ADD's or EDIT's TYPE, the waypoints with the prompted-for waypoint of that
-- type, and the mode prompting for its label. A choice the prompt does not list changes nothing.
choose
    :: Mode
    -> [Waypoint]
    -> Int
    -- ^ The choice's place among the choices, from 0.
    -> (Mode, [Waypoint])
choose mode waypoints choice = case (mode, [minBound ..] !? choice) of
    (MapMode page@MapPage{subPage = PointEdit (Just index) (Just TypeField)}, Just pointType) ->
        ( MapMode page{subPage = PointEdit (Just index) (Just LabelField)}
        , retypeWaypoint waypoints index pointType
        )
    (MapMode page@MapPage{subPage = PointAdd (Just index) TypeField}, Just pointType) ->
        ( MapMode page{subPage = PointAdd (Just index) LabelField}
        , retypeWaypoint waypoints index pointType
        )
    _ -> (mode, waypoints)

-- | Text entered at a mode's prompt, and the prompt closed: at ADD's, the waypoints with the prompted-for
-- waypoint called the text, out of ADD format; at EDIT's, the same, staying in EDIT format; at POINT>'s, the mode
-- reviewing the waypoint the text names, if any, or on the ROUTE sub-page choosing it to add, if it is off the
-- route.
enterText
    :: Mode
    -> [Waypoint]
    -> Text
    -> [Int]
    -- ^ The route.
    -> (Mode, [Waypoint])
enterText mode waypoints text route = case mode of
    MapMode page -> case page.subPage of
        PointAdd (Just index) LabelField ->
            (MapMode page{subPage = PointSubPage Nothing NoPointPrompt}, nameWaypoint waypoints index text)
        PointEdit (Just index) (Just LabelField) ->
            (MapMode page{subPage = PointEdit (Just index) Nothing}, nameWaypoint waypoints index text)
        PointSubPage reviewing PromptingPoint ->
            (MapMode page{subPage = PointSubPage (indexNamed waypoints text <|> reviewing) NoPointPrompt}, waypoints)
        RouteSubPage routePage@RoutePage{prompt = PromptingPoint} ->
            ( MapMode
                page
                    { subPage =
                        RouteSubPage
                            RoutePage
                                { format = routePage.format
                                , reviewing = case indexNamed waypoints text of
                                    Just index | index `notElem` route -> Just index
                                    _ -> routePage.reviewing
                                , scroll = routePage.scroll
                                , prompt = NoPointPrompt
                                }
                    }
            , waypoints
            )
        _ -> (mode, waypoints)
    _ -> (mode, waypoints)

-- | YES in the DEL format: the waypoints and every route without the reviewed waypoint, or with MULTIPLE on the
-- selected ones, navigation following, no longer going direct to one of them, and the mode out of DEL format;
-- nothing changes while none is reviewed or selected.
confirmDelete :: Mode -> [Waypoint] -> Routes -> Navigation -> (Mode, [Waypoint], Routes, Navigation)
confirmDelete mode waypoints routes navigation = case mode of
    MapMode page@MapPage{subPage = PointDelete _ (Just many)} | not (Set.null many) -> without page (Set.toList many)
    MapMode page@MapPage{subPage = PointDelete (Just index) Nothing} -> without page [index]
    _ -> (mode, waypoints, routes, navigation)
  where
    without page indexes =
        let (left, others, next) = foldl' deleted (waypoints, routes, navigation) indexes
        in (MapMode page{subPage = PointSubPage Nothing NoPointPrompt}, left, others, next)

-- | Waypoints, routes and navigation without the waypoint of an index.
deleted :: ([Waypoint], Routes, Navigation) -> Int -> ([Waypoint], Routes, Navigation)
deleted (waypoints, routes, navigation) index =
    ( deleteWaypoint waypoints index
    , leaving routes index
    , if next.direct == Just index then Navigation{leg = next.leg, direct = Nothing, origin = Nothing} else next
    )
  where
    next = afterRemoval navigation (visits (currentRoute routes) index)

-- | The route positions that visit the waypoint of an index.
visits :: [Int] -> Int -> [Int]
visits route index = [position | (position, i) <- zip [0 ..] route, i == index]

-- | The route window's slots, R2 to R5.
windowSlots :: Int
windowSlots = 4

-- | How far the route window scrolls over a route: its entries are the route's points, then its END.
maxScroll :: [Int] -> Int
maxScroll route = max 0 (length route + 1 - windowSlots)

-- | A page in ADD format scrolled to show its END if the page it comes from showed the route's last point.
withEnd
    :: RoutePage
    -- ^ The page in ADD format.
    -> RoutePage
    -- ^ The page it comes from.
    -> [Int]
    -- ^ The route.
    -> RoutePage
withEnd adding page route
    | scrollOf page route + windowSlots >= length route = scrolledTo (maxScroll route) adding
    | otherwise = adding

-- | A page's scroll, kept within a route as it is now.
scrollOf :: RoutePage -> [Int] -> Int
scrollOf page route = clamp (0, maxScroll route) page.scroll

-- | Whether a label is underlined: the route window's mark for the point navigation heads to.
data Underline = NotUnderlined | Underlined
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | A route window row.
data RouteRow = RouteRow
    { label :: Text
    , display :: KeyDisplay
    , underline :: Underline
    , position :: Int
    -- ^ The route position the row's slot stands for.
    }
    deriving stock (Eq, Show)

-- | The route window, over slots R2 to R5.
data RouteWindow = RouteWindow
    { title :: Text
    -- ^ The route's name.
    , rows :: [Maybe RouteRow]
    -- ^ The rows top down, the route running from the bottom up to its END; 'Nothing' where a slot is empty.
    }
    deriving stock (Eq, Show)

-- | The route window on the ROUTE sub-page: the reviewed point is boxed, the point navigation heads to
-- underlined, and END disabled but in ADD format with a point to put there. 'Nothing' off the ROUTE sub-page.
routeWindow
    :: Mode
    -> [Int]
    -- ^ The route.
    -> Navigation
    -> Text
    -- ^ The route's name.
    -> Int
    -- ^ How many more rows to give at each end, for a swipe to bring in.
    -> Maybe RouteWindow
routeWindow mode route navigation name peek = case mode of
    MapMode MapPage{subPage = RouteSubPage page} ->
        Just
            RouteWindow
                { title = name
                , rows =
                    [ row page (scrollOf page route + slot)
                    | slot <- reverse [negate peek .. windowSlots - 1 + peek]
                    ]
                }
    _ -> Nothing
  where
    row page position
        | position < 0 = Nothing
        | Just index <- route !? position =
            Just
                RouteRow
                    { label = indexTextOf index
                    , display = boxedIf (Just index == page.reviewing)
                    , underline = if heading index position then Underlined else NotUnderlined
                    , position
                    }
        | position == length route =
            Just
                RouteRow
                    { label = "END"
                    , display = case page of
                        RoutePage{format = AddFormat, reviewing = Just _} -> Plain
                        _ -> Disabled
                    , underline = NotUnderlined
                    , position
                    }
        | otherwise = Nothing
    heading index position = case navigation.direct of
        Just direct -> index == direct
        Nothing -> position == navigation.leg

-- | A press on the route window slot for a route position: in ADD format, the chosen waypoint goes there, ending
-- the choice; in DEL format, the point there leaves the route, navigation following either edit; in DIR format,
-- navigation takes a direct route to it, ending the format. Otherwise its point is reviewed. END does only ADD's.
pressRouteSlot
    :: Mode
    -> [Int]
    -- ^ The route.
    -> Navigation
    -> Int
    -- ^ The route position.
    -> (Mode, [Int], Navigation)
pressRouteSlot mode route navigation position = case (mode, route !? position) of
    (MapMode MapPage{subPage = RouteSubPage RoutePage{format = AddFormat, reviewing = Just index}}, _) ->
        (review mode (Just index), insertIntoRoute route position index, afterInsert navigation position)
    (MapMode MapPage{subPage = RouteSubPage RoutePage{format = AddFormat}}, _) -> (mode, route, navigation)
    (MapMode MapPage{subPage = RouteSubPage RoutePage{format = DeleteFormat}}, Just _) ->
        (mode, take position route <> drop (position + 1) route, afterRemoval navigation [position])
    (MapMode MapPage{subPage = RouteSubPage RoutePage{format = DirectFormat}}, Just index) ->
        let (plain, direct) = directTo mode navigation index
        in (plain, route, direct)
    (_, Just index) -> (review mode (Just index), route, navigation)
    (_, Nothing) -> (mode, route, navigation)

-- | DIR format's choice of a waypoint: navigation with a direct route to it, and the mode out of DIR format.
directTo
    :: Mode
    -> Navigation
    -> Int
    -- ^ The waypoint's index.
    -> (Mode, Navigation)
directTo mode navigation index =
    (unformatted mode, Navigation{leg = navigation.leg, direct = Just index, origin = Nothing})

-- | A tap on a waypoint in DEL format: the route without it, navigation following.
leaveRouteAt
    :: Mode
    -> [Int]
    -- ^ The route.
    -> Navigation
    -> Int
    -- ^ The waypoint's index.
    -> (Mode, [Int], Navigation)
leaveRouteAt mode route navigation index
    | index `elem` route = (mode, leaveRoute route index, afterRemoval navigation (visits route index))
    | otherwise = (mode, route, navigation)

-- | A tap in DRAW format: the route with the waypoint touched on its end, or, touching none, the waypoints with a
-- new one where it touched and that on the route's end; the mode scrolled to keep the end in view. A tap on the
-- route's last point changes nothing.
drawPoint
    :: Mode
    -> [Waypoint]
    -> [Int]
    -- ^ The route.
    -> Place
    -- ^ Where the tap touched.
    -> Maybe Int
    -- ^ The index of the waypoint touched, if one was.
    -> (Mode, [Waypoint], [Int])
drawPoint mode waypoints route position touched
    | isJust touched && touched == listToMaybe (reverse route) = (mode, waypoints, route)
    | otherwise = (scrolled, points, drawn)
  where
    (points, index) = case touched of
        Just existing -> (waypoints, existing)
        Nothing -> (addWaypoint waypoints position, nextIndex waypoints)
    drawn = route <> [index]
    scrolled = case mode of
        MapMode page@MapPage{subPage = RouteSubPage routePage} ->
            MapMode page{subPage = RouteSubPage (scrolledTo (maxScroll drawn) routePage)}
        _ -> mode

-- | A mode out of the ROUTE sub-page's format.
unformatted :: Mode -> Mode
unformatted = \case
    MapMode page@MapPage{subPage = RouteSubPage routePage} ->
        MapMode page{subPage = RouteSubPage (inFormat PlainFormat routePage)}
    mode -> mode

-- | An open list's scroll.
data ListScroll = ListScroll
    { at :: Int
    -- ^ How many entries the list is scrolled past.
    , last :: Int
    -- ^ The furthest the list scrolls.
    }
    deriving stock (Eq, Show)

-- | The open list's scroll: the route window's over a route, the route menu's, or the point menu's over a count
-- of waypoints; 'Nothing' with none open.
listScroll
    :: Mode
    -> [Int]
    -- ^ The route.
    -> Int
    -- ^ How many waypoints there are.
    -> Maybe ListScroll
listScroll mode route points = case mode of
    MapMode MapPage{subPage = RouteSubPage page} -> Just ListScroll{at = scrollOf page route, last = maxScroll route}
    RouteMenuMode menu -> Just ListScroll{at = menu.scroll, last = lastRouteScroll}
    PointMenuMode menu -> Just ListScroll{at = menu.scroll, last = lastPointPage points}
    MapMode _ -> Nothing

-- | How many routes the route menu shows at a time.
routeMenuColumns :: Int
routeMenuColumns = 4

-- | The furthest the route menu scrolls: with the last route in its last column.
lastRouteScroll :: Int
lastRouteScroll = length routeNames - routeMenuColumns

-- | A menu's page, counted from 1, that starts at or before the first entry it shows, among its pages.
data MenuPage = MenuPage
    { page :: Int
    , pages :: Int
    -- ^ How many pages the menu has.
    }
    deriving stock (Eq, Show)

-- | The route menu's page; 'Nothing' off the route menu.
routeMenuPage :: Mode -> Maybe MenuPage
routeMenuPage = \case
    RouteMenuMode menu ->
        Just
            MenuPage
                { page = menu.scroll `quot` routeMenuColumns + 1
                , pages = (length routeNames + routeMenuColumns - 1) `quot` routeMenuColumns
                }
    MapMode _ -> Nothing
    PointMenuMode _ -> Nothing

-- | Whether a route is the one navigation follows.
data RouteStanding = OtherRoute | CurrentRoute
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | A route as the route menu lists it.
data RouteColumn = RouteColumn
    { index :: Int
    -- ^ Its place in 'routeNames'.
    , name :: Text
    , display :: KeyDisplay
    , current :: RouteStanding
    , stats :: [Text]
    -- ^ The lines of the route's box under its name; see 'routeStats'.
    }
    deriving stock (Eq, Show)

-- | The route menu's columns, left to right, from its scroll on, the route chosen in DELETE boxed, or else the
-- current one; 'Nothing' past the routes. 'Nothing' off the route menu.
routeMenu
    :: Mode
    -> Routes
    -> [Waypoint]
    -- ^ The waypoints the routes' points are among.
    -> Int
    -- ^ How many more columns to give at each end, for a swipe to bring in.
    -> Maybe [Maybe RouteColumn]
routeMenu mode routes waypoints peek = case mode of
    RouteMenuMode menu ->
        Just [column menu i | i <- [menu.scroll - peek .. menu.scroll + routeMenuColumns + peek - 1]]
    MapMode _ -> Nothing
    PointMenuMode _ -> Nothing
  where
    column menu i = do
        name <- if i < 0 then Nothing else routeNames !? i
        Just
            RouteColumn
                { index = i
                , name
                , display = boxedIf (i == fromMaybe routes.current menu.deleting)
                , current = if i == routes.current then CurrentRoute else OtherRoute
                , stats =
                    routeStats
                        [ waypoint.position
                        | index <- fromMaybe [] (routes.sequences !? i)
                        , Just waypoint <- [waypointNumbered waypoints index]
                        ]
                }

-- | A route box's lines for the route through some places: @PTS@ over how many, a blank line, and @KM@ over its
-- length to a tenth, or @M@ over whole meters under 200 m, as in the waypoint status window; the numbers held at
-- 999 and 999.9. None for a route with no points.
routeStats :: [Place] -> [Text]
routeStats points
    | null points = []
    | otherwise = ["PTS", Text.pack (show (min (length points) 999)), ""] <> distance
  where
    km = pathKm points
    distance
        | km < 0.2 = ["M", Text.pack (show (roundHalfAway (km * 1000)))]
        | otherwise = ["KM", fixed 1 (min km 999.9)]

-- | The current route's waypoints, for the route menu's preview map; 'Nothing' off the route menu.
routePreview :: Mode -> Routes -> [Waypoint] -> Maybe [Waypoint]
routePreview mode routes waypoints = case mode of
    RouteMenuMode _ -> Just (mapMaybe (waypointNumbered waypoints) (currentRoute routes))
    MapMode _ -> Nothing
    PointMenuMode _ -> Nothing

-- | A press on a route in the route menu: in NEW, the routes with it current, even if it was, navigation starting
-- at its first point, a direct route ending; in DELETE, the mode with it chosen for YES or NO.
pressRouteMenu
    :: Mode
    -> Routes
    -> Navigation
    -> Int
    -- ^ The route's place in 'routeNames'.
    -> (Mode, Routes, Navigation)
pressRouteMenu mode routes navigation index = case mode of
    RouteMenuMode RouteMenu{select = NewRoute} ->
        (mode, withCurrent routes index, Navigation{leg = 0, direct = Nothing, origin = navigation.origin})
    RouteMenuMode menu ->
        ( RouteMenuMode RouteMenu{map = menu.map, select = menu.select, scroll = menu.scroll, deleting = Just index}
        , routes
        , navigation
        )
    MapMode _ -> (mode, routes, navigation)
    PointMenuMode _ -> (mode, routes, navigation)

-- | YES in the route menu's DELETE: the routes with the chosen route emptied, navigation following, and the mode
-- back in NEW; nothing changes while none is chosen.
confirmRouteDelete :: Mode -> Routes -> Navigation -> (Mode, Routes, Navigation)
confirmRouteDelete mode routes navigation = case mode of
    RouteMenuMode menu@RouteMenu{deleting = Just index} ->
        ( RouteMenuMode (renewed menu)
        , withSequence routes index []
        , if index == routes.current
            then afterRemoval navigation [0 .. length (currentRoute routes) - 1]
            else navigation
        )
    _ -> (mode, routes, navigation)

-- | REVERSE ROUTE: the routes with the current one turned around, navigation heading to the same point along it.
reverseRoute :: Routes -> Navigation -> (Routes, Navigation)
reverseRoute routes navigation =
    ( withRoute routes (reverse route)
    , Navigation
        { leg = clamp (0, length route) (length route - 1 - navigation.leg)
        , direct = navigation.direct
        , origin = navigation.origin
        }
    )
  where
    route = currentRoute routes

-- | How many waypoints the point menu shows at a time, one on each side key's line.
pointMenuRows :: Int
pointMenuRows = 6

-- | The scroll of the point menu's last page start, for a count of waypoints.
lastPointPage :: Int -> Int
lastPointPage points = max 0 ((points - 1) `quot` pointMenuRows * pointMenuRows)

-- | The point menu's page, for a count of waypoints; 'Nothing' off the point menu.
pointMenuPage
    :: Mode
    -> Int
    -- ^ How many waypoints there are.
    -> Maybe MenuPage
pointMenuPage mode points = case mode of
    PointMenuMode menu ->
        Just
            MenuPage
                { page = menu.scroll `quot` pointMenuRows + 1
                , pages = lastPointPage points `quot` pointMenuRows + 1
                }
    MapMode _ -> Nothing
    RouteMenuMode _ -> Nothing

-- | A waypoint as the point menu lists it.
data PointRow = PointRow
    { index :: Int
    -- ^ The waypoint's index.
    , lines :: [Text]
    -- ^ The row's lines.
    , display :: KeyDisplay
    -- ^ How the row's expand key is drawn: boxed while the row is expanded.
    }
    deriving stock (Eq, Show)

-- | The point menu's rows, top down, from its scroll on, the waypoints in index order: each one line, or the
-- review's lines, with its bearing and distance from the phone, while expanded; 'Nothing' past the last waypoint,
-- and off the point menu.
pointMenu
    :: TimeZone
    -- ^ The zone whose clock an expanded row's ETA is read on.
    -> Mode
    -> [Waypoint]
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> UTCTime
    -- ^ Now.
    -> Int
    -- ^ How many more rows to give at each end, for a swipe to bring in.
    -> Maybe [Maybe PointRow]
pointMenu zone mode waypoints here date peek = case mode of
    PointMenuMode menu ->
        Just [row menu <$> listedAt i | i <- [menu.scroll - peek .. menu.scroll + pointMenuRows + peek - 1]]
    MapMode _ -> Nothing
    RouteMenuMode _ -> Nothing
  where
    listed = sortOn (.index) waypoints
    listedAt i = if i < 0 then Nothing else listed !? i
    row menu waypoint
        | Just waypoint.index == menu.expanded =
            PointRow{index = waypoint.index, lines = reviewLines zone waypoint here date, display = Boxed}
        | otherwise = PointRow{index = waypoint.index, lines = [pointRowText waypoint], display = Plain}

-- | A waypoint's collapsed row in the point menu: index, type code, label and coordinates, in fixed columns.
pointRowText :: Waypoint -> Text
pointRowText waypoint =
    Text.unwords
        [ Text.justifyLeft 3 ' ' (indexText waypoint)
        , typeCode waypoint.pointType
        , Text.justifyLeft labelLimit ' ' (fromMaybe "" waypoint.label)
        , latLonText waypoint.position
        ]

-- | A mode after a press on the expand key at a waypoint's row: that row expanded, or none if it was.
togglePointInfo
    :: Mode
    -> Int
    -- ^ The waypoint's index.
    -> Mode
togglePointInfo mode index = case mode of
    PointMenuMode menu ->
        PointMenuMode
            PointMenu
                { map = menu.map
                , scroll = menu.scroll
                , expanded = if Just index == menu.expanded then Nothing else Just index
                }
    MapMode _ -> mode
    RouteMenuMode _ -> mode

-- | A mode after a tap on a waypoint's row in the point menu, the TSD's acquisition: back on the POINT sub-page
-- reviewing it, the map free to be centered on it.
acquirePoint
    :: Mode
    -> Int
    -- ^ The waypoint's index.
    -> Mode
acquirePoint mode index = case mode of
    PointMenuMode menu ->
        MapMode (menu.map){subPage = PointSubPage (Just index) NoPointPrompt, centering = FreeCentering}
    MapMode _ -> mode
    RouteMenuMode _ -> mode
