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
    , routeMenuColumns
    , pointMenuRows
    ) where

import Chartta.Points.Waypoint (Waypoint (..), indexTextOf, typeText, waypointNumbered)
import Chartta.Routes.Route (routeNames)
import Data.Maybe (isJust)
import Data.Ord (clamp)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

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
    SoftKeyLayout{top = keys layout.top, left = keys layout.left, right = keys layout.right, bottom = keys layout.bottom}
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

-- | How many routes the route menu shows at a time.
routeMenuColumns :: Int
routeMenuColumns = 4

-- | The furthest the route menu scrolls: with the last route in its last column.
lastRouteScroll :: Int
lastRouteScroll = length routeNames - routeMenuColumns

-- | How many waypoints the point menu shows at a time, one on each side key's line.
pointMenuRows :: Int
pointMenuRows = 6

-- | The scroll of the point menu's last page start, for a count of waypoints.
lastPointPage :: Int -> Int
lastPointPage points = max 0 ((points - 1) `quot` pointMenuRows * pointMenuRows)
