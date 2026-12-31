-- | The TSD page model as data: the page the display is on, the soft keys
-- it shows, and what a key press does (ARCHITECTURE.md, decision 5).
--
-- Keys are here once they work; each has its slot from the start.
module Chartta.Mode
    ( Mode (..)
    , MapPage (..)
    , Orientation (..)
    , Centering (..)
    , SubPage (..)
    , Menu (..)
    , Visibility (..)
    , Action (..)
    , SoftKey (..)
    , Opens (..)
    , KeyDisplay (..)
    , SoftKeys (..)
    , centerMark
    , backMark
    , onMark
    , upMark
    , downMark
    , expandMark
    , mapPage
    , mapOf
    , inUtil
    , pointPageIn
    , onPointPage
    , routePageIn
    , onRoutePage
    , showsPosition
    , showsAhead
    , softKeys
    , press
    )
where

import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text

import Chartta.PointPage
    ( Adding (..)
    , Asking (..)
    , Draft (..)
    , Format (..)
    , PointAction (..)
    , PointPage (..)
    , pointPage
    , pressPoint
    , review
    , reviewed
    )
import Chartta.Points (Points, Waypoint (..), indexText, typeName)
import Chartta.RouteMenu (Picking (..), RoutesAction (..), pressRoutes)
import Chartta.RoutePage (RouteAction (..), RoutePage (..), pressRoute, routePage)
import Chartta.RoutePage qualified as RoutePage
import Chartta.Routes (Plan (..), withPoints)

data Mode
    = MapMode MapPage
    | -- | The licenses, a page of its own over the map that it returns to.
      LicenseMode MapPage
    | -- | The list of all points, likewise, with the number of the one whose row
      -- is expanded.
      PointMenuMode MapPage (Maybe Int)
    | -- | The list of all routes, likewise.
      RouteMenuMode MapPage Picking
    deriving (Eq, Show)

data MapPage = MapPage
    { orientation :: Orientation
    , centering :: Centering
    , subPage :: SubPage
    , menu :: Maybe Menu
    , position :: Visibility
      -- ^ The window that says where the phone is.
    , ahead :: Visibility
      -- ^ The window that says how far navigation's destination is.
    , frame :: Visibility
      -- ^ The bezel's button lines and the control area's frame.
    , grid :: Visibility
    }
    deriving (Eq, Show)

data Orientation
    = -- | North at the top; the map never turns.
      NorthUp
    | -- | Turned by the user's fingers.
      Free
    deriving (Eq, Show, Enum, Bounded)

data Centering
    = -- | The map stays where the fingers put it.
      Loose
    | -- | The map keeps the phone's position at its center.
      OnPosition
    deriving (Eq, Show, Enum, Bounded)

data SubPage
    = NoSubPage
    | ShowSubPage
    | UtilSubPage
    | -- | UTIL's, asking whether to delete the maps.
      DeletingMaps
    | -- | The points on the map.
      PointSubPage PointPage
    | -- | The current route.
      RouteSubPage RoutePage
    deriving (Eq, Show)

-- | A menu over a side column, for dragging in.
data Menu = ZoomMenu | BrightnessMenu | HueMenu
    deriving (Eq, Show, Enum, Bounded)

data Visibility = Shown | Hidden
    deriving (Eq, Show, Enum, Bounded)

data Action
    = ToggleNorthUp
    | -- | The crosshairs.
      ToggleCenter
    | TogglePosition
    | ToggleAhead
    | ToggleShow
    | ToggleUtil
    | TogglePoint
    | OnPoints PointAction
    | TogglePointMenu
    | ToggleRoute
    | OnRoute RouteAction
    | ToggleRouteMenu
    | OnRoutes RoutesAction
    | -- | The arrows of the point menu, the route menu and the route's window: on
      -- is to its END.
      NextPage
    | PageBefore
    | -- | The key at the row of the point of this number.
      Expand Int
    | -- | The row itself.
      Acquire Int
    | ToggleLicense
    | ToggleFrame
    | ToggleGrid
    | AskToDeleteMaps
    | -- | YES.
      DeleteMaps
    | -- | NO.
      KeepMaps
    | Open Menu
    | CloseMenu
    deriving (Eq, Ord, Show)

deriving instance Ord Menu

data SoftKey = SoftKey
    { label :: Text
      -- ^ Or a mark, such as 'centerMark'.
    , opens :: Opens
    , display :: KeyDisplay
    , action :: Action
    }
    deriving (Eq, Show)

data Opens
    = -- | It commands an action or sets an option.
      Nowhere
    | SubPage
    deriving (Eq, Show)

data KeyDisplay
    = Plain
    | -- | The option is on.
      Boxed
    | -- | What the key opened is being entered: its value is boxed, the line under
      -- its name.
      Entering
    | -- | Boxed at partial intensity: the page it opens has a page of its own
      -- open over it.
      Partial
    | -- | Barred beside its label: it can't be pressed now.
      Disabled
    deriving (Eq, Show, Enum, Bounded)

-- | The side columns' slots top down, and the rows' four left to right. A column can end early.
data SoftKeys = SoftKeys
    { left, right, top, bottom :: [Maybe SoftKey]
    }
    deriving (Eq, Show)

-- | The centering key's label, drawn as crosshairs.
centerMark :: Text
centerMark = "⌖"

-- | The labels of the keys that page back and on, or up and down, and of the
-- one that expands a row, drawn as arrows.
backMark, onMark, upMark, downMark, expandMark :: Text
backMark = "⇦"
onMark = "⇨"
upMark = "⇧"
downMark = "⇩"
expandMark = "◁"

-- | The map alone, as it is at first.
mapPage :: MapPage
mapPage =
    MapPage
        { orientation = NorthUp
        , centering = Loose
        , subPage = NoSubPage
        , menu = Nothing
        , position = Hidden
        , ahead = Hidden
        , frame = Shown
        , grid = Shown
        }

-- | The map that a mode shows or returns to.
mapOf :: Mode -> MapPage
mapOf = \case
    MapMode page -> page
    LicenseMode page -> page
    PointMenuMode page _ -> page
    RouteMenuMode page _ -> page

-- | Whether the window that says where the phone is has its place.
showsPosition :: Mode -> Bool
showsPosition = showing (.position)

-- | Whether the window that says how far navigation's destination is does.
showsAhead :: Mode -> Bool
showsAhead = showing (.ahead)

showing :: (MapPage -> Visibility) -> Mode -> Bool
showing which = \case
    MapMode page -> which page == Shown && page.subPage `elem` [NoSubPage, ShowSubPage]
    LicenseMode _ -> False
    PointMenuMode _ _ -> False
    RouteMenuMode _ _ -> False

-- | Whether UTIL is open.
inUtil :: MapPage -> Bool
inUtil page = page.subPage `elem` [UtilSubPage, DeletingMaps]

-- | The POINT sub-page, while it is open.
pointPageIn :: Mode -> Maybe PointPage
pointPageIn = \case
    MapMode MapPage{subPage = PointSubPage page} -> Just page
    _ -> Nothing

-- | Does something to the POINT sub-page, while it is open.
onPointPage :: (PointPage -> PointPage) -> Mode -> Mode
onPointPage change = \case
    MapMode page@MapPage{subPage = PointSubPage points} -> MapMode page{subPage = PointSubPage (change points)}
    mode -> mode

-- | The ROUTE sub-page, while it is open.
routePageIn :: Mode -> Maybe RoutePage
routePageIn = \case
    MapMode MapPage{subPage = RouteSubPage page} -> Just page
    _ -> Nothing

-- | Does something to the ROUTE sub-page, while it is open.
onRoutePage :: (RoutePage -> RoutePage) -> Mode -> Mode
onRoutePage change = \case
    MapMode page@MapPage{subPage = RouteSubPage route} -> MapMode page{subPage = RouteSubPage (change route)}
    mode -> mode

-- | A mode's keys, disabled where their action is one of these.
softKeys :: Set Action -> Points -> Mode -> SoftKeys
softKeys offLimits points mode =
    SoftKeys
        { left = known <$> keys.left
        , right = known <$> keys.right
        , top = known <$> keys.top
        , bottom = known <$> keys.bottom
        }
    where
        keys = case mode of
            MapMode page -> mapKeys points page
            LicenseMode _ ->
                SoftKeys
                    { left = []
                    , right = []
                    , top = []
                    , bottom =
                        [ Nothing
                        , Just (SoftKey "LICENSE" SubPage Boxed ToggleLicense)
                        , Nothing
                        , Just (SoftKey "UTIL" SubPage Partial ToggleUtil)
                        ]
                    }
            PointMenuMode _ _ ->
                SoftKeys
                    { left = []
                    , right = []
                    , top =
                        [ Just (SoftKey backMark Nowhere Plain PageBefore)
                        , Just (SoftKey onMark Nowhere Plain NextPage)
                        ]
                    , bottom =
                        [ Nothing
                        , Just (SoftKey "POINT" SubPage Partial TogglePoint)
                        , Nothing
                        , Just (SoftKey "PT MENU" SubPage Boxed TogglePointMenu)
                        ]
                    }
            RouteMenuMode _ picking ->
                SoftKeys
                    { left = replicate 3 Nothing <> (Just <$> choices picking)
                    , right =
                        replicate 4 Nothing <> [Just (SoftKey "REVERSE\nROUTE" Nowhere Plain (OnRoutes ReverseRoute))]
                    , top = []
                    , bottom =
                        [ Just (SoftKey backMark Nowhere Plain PageBefore)
                        , Just (SoftKey onMark Nowhere Plain NextPage)
                        , Just (SoftKey "ROUTE" SubPage Partial ToggleRoute)
                        , Just (SoftKey "RT MENU" SubPage Boxed ToggleRouteMenu)
                        ]
                    }
        choices = \case
            Emptying (Just _) ->
                [SoftKey "YES" Nowhere Plain (OnRoutes EmptyRoute), SoftKey "NO" Nowhere Plain (OnRoutes KeepRoute)]
            picking ->
                [ SoftKey "NEW" Nowhere (if picking == Following then Boxed else Plain) (OnRoutes PickToFollow)
                , SoftKey "DELETE" Nowhere (if picking == Following then Plain else Boxed) (OnRoutes PickToEmpty)
                ]
        known = fmap (\key -> if key.action `Set.member` offLimits then key{display = Disabled} else key)

mapKeys :: Points -> MapPage -> SoftKeys
mapKeys points page =
    SoftKeys
        { left = case (page.menu, page.subPage) of
            (Just BrightnessMenu, _) -> []
            (Just HueMenu, _) -> []
            (_, NoSubPage) ->
                [Just showKey, Just (SoftKey "POSITION" Nowhere (boxedIf (page.position == Shown)) TogglePosition)]
            (_, ShowSubPage) ->
                [ Just showKey
                , Just (SoftKey "BRIGHT" Nowhere Plain (Open BrightnessMenu))
                  -- The TSD has it at T5 of its MAP sub-page.
                , Just (SoftKey "GRID" Nowhere (boxedIf (page.grid == Shown)) ToggleGrid)
                , Just (SoftKey "WAYPOINT DATA" Nowhere (boxedIf (page.ahead == Shown)) ToggleAhead)
                , Just (SoftKey "HUE" Nowhere Plain (Open HueMenu))
                ]
            (_, UtilSubPage) -> [Nothing, Nothing, Nothing, Just (SoftKey "DELETE\nMAPS" Nowhere Plain AskToDeleteMaps)]
            (_, PointSubPage it) -> pointKeys points it
            (_, RouteSubPage it) -> routeKeys showKey it
            -- In place of L3 and L4, as on the TSD.
            (_, DeletingMaps) ->
                [ Nothing
                , Nothing
                , Just (SoftKey "YES" Nowhere Plain DeleteMaps)
                , Just (SoftKey "NO" Nowhere Plain KeepMaps)
                ]
        , right = case (page.menu, page.subPage) of
            (Just ZoomMenu, _) -> []
            -- The route's window is between them.
            (_, RouteSubPage _) ->
                [Just (SoftKey upMark Nowhere Plain NextPage)]
                    <> replicate 4 Nothing
                    <> [Just (SoftKey downMark Nowhere Plain PageBefore)]
            _ ->
                [ Just (SoftKey "N-UP" Nowhere (boxedIf (page.orientation == NorthUp)) ToggleNorthUp)
                , Just (SoftKey centerMark Nowhere (boxedIf (page.centering == OnPosition)) ToggleCenter)
                , Just (SoftKey "ZOOM" Nowhere Plain (Open ZoomMenu))
                ]
                    <> [ key
                       | inUtil page
                         -- Beside UTIL.
                       , key <-
                            [ Nothing
                            , Nothing
                            , Just (SoftKey "FRAME" Nowhere (boxedIf (page.frame == Shown)) ToggleFrame)
                            ]
                       ]
        , top = []
        , bottom =
            [ Nothing
            , Just $
                if inUtil page
                    then SoftKey "LICENSE" SubPage Plain ToggleLicense
                    else SoftKey "POINT" SubPage (boxedIf inPoint) TogglePoint
            , if inUtil page then Nothing else Just (SoftKey "ROUTE" SubPage (boxedIf inRoute) ToggleRoute)
            , Just $ case page.subPage of
                RouteSubPage _ -> SoftKey "RT MENU" SubPage Plain ToggleRouteMenu
                PointSubPage _ -> SoftKey "PT MENU" SubPage Plain TogglePointMenu
                _ -> SoftKey "UTIL" SubPage (boxedIf (inUtil page)) ToggleUtil
            ]
        }
    where
        inPoint = case page.subPage of PointSubPage _ -> True; _ -> False
        inRoute = case page.subPage of RouteSubPage _ -> True; _ -> False
        showKey = SoftKey "SHOW" SubPage (boxedIf (page.subPage == ShowSubPage)) ToggleShow
        boxedIf on = if on then Boxed else Plain

-- | The keys at the left of the POINT sub-page.
pointKeys :: Points -> PointPage -> [Maybe SoftKey]
pointKeys points page = case page.format of
    Reviewing asking ->
        [ Just (pointKey (OnPoints ToggleAsking) asking (reviewed page))
        , Just (key "ADD" Plain ToggleAdd)
        , Just (key "EDIT" Plain ToggleEdit)
        , Just (key "DEL" Plain AskToDelete)
        ]
    Adding adding -> [typeKey' adding, Just (key "ADD" Boxed ToggleAdd)]
    Editing asked ->
        [ Just (typeKey ((.kind) <$> (reviewed page >>= (`Map.lookup` points))) (maybe Plain (const Entering) asked) ToggleType)
        , Nothing
        , Just (key "EDIT" Boxed ToggleEdit)
        ]
    Deleting asking ->
        Just (pointKey (OnPoints ToggleAsking) asking (reviewed page))
            : Nothing
            : answers (case asking of Quiet -> Plain; AskingPoint -> Disabled) Plain
    DeletingMany _ -> Nothing : Nothing : answers Plain Boxed
    where
        key label display action = SoftKey label Nowhere display (OnPoints action)
        typeKey kind = key (Text.intercalate "\n" ("TYPE>" : [typeName it | Just it <- [kind]]))
        typeKey' = \case
            Placing -> Just (typeKey Nothing Plain ToggleKeying)
            Describing Draft{at = Nothing, kind} _ -> Just (typeKey (Just kind) Entering ToggleKeying)
            Describing _ _ -> Nothing
        answers yes many =
            [ Just (key "YES" yes DeletePoints)
            , Just (key "NO" Plain KeepPoints)
            , Just (key "MULTIPLE" many ToggleMany)
            ]

-- | The key that asks for a point's number, which it shows.
pointKey :: Action -> Asking -> Maybe Int -> SoftKey
pointKey action asking index =
    SoftKey
        (Text.intercalate "\n" ("POINT>" : [indexText it | Just it <- [index]]))
        Nowhere
        (case asking of Quiet -> Plain; AskingPoint -> Entering)
        action

-- | The keys at the left of the ROUTE sub-page, given SHOW.
routeKeys :: SoftKey -> RoutePage -> [Maybe SoftKey]
routeKeys showKey page =
    Just
        <$> [ case page.format of
                RoutePage.Adding asking -> pointKey (OnRoute ToggleNaming) asking page.picked
                _ -> showKey
            , key "ADD" (case page.format of RoutePage.Adding _ -> True; _ -> False) ToggleAdding
            , key "DRAW" (page.format == RoutePage.Drawing) ToggleDrawing
            , key "DEL" (page.format == RoutePage.Removing) ToggleRemoving
            , key "DIR" (page.format == RoutePage.Directing) ToggleDirecting
            ]
    where
        key label on action = SoftKey label Nowhere (if on then Boxed else Plain) (OnRoute action)

-- | The plan and the mode after a key press. Another page or sub-page closes an open menu.
press :: Action -> (Plan, Mode) -> (Plan, Mode)
press action (plan, mode) = case (mode, action) of
    (MapMode page@MapPage{subPage = PointSubPage it}, OnPoints act) ->
        let (points, it') = pressPoint act (plan.points, it)
         in (withPoints points plan, MapMode page{subPage = PointSubPage it'})
    (MapMode page@MapPage{subPage = RouteSubPage it}, OnRoute act) ->
        (\it' -> MapMode page{subPage = RouteSubPage it'}) <$> pressRoute act (plan, it)
    (RouteMenuMode page picking, OnRoutes act) -> RouteMenuMode page <$> pressRoutes act (plan, picking)
    _ -> (plan, pressed action mode)

-- | What a key that leaves the plan alone does.
pressed :: Action -> Mode -> Mode
pressed action mode = case (mode, action) of
    (MapMode page, ToggleNorthUp) ->
        MapMode page{orientation = case page.orientation of NorthUp -> Free; Free -> NorthUp}
    (MapMode page, ToggleCenter) ->
        MapMode page{centering = case page.centering of Loose -> OnPosition; OnPosition -> Loose}
    (MapMode page, TogglePosition) -> MapMode page{position = other page.position}
    (MapMode page, ToggleAhead) -> MapMode page{ahead = other page.ahead}
    (MapMode page, ToggleShow) -> MapMode (toggled ShowSubPage page)
    (MapMode page, ToggleUtil) ->
        MapMode page{subPage = if inUtil page then NoSubPage else UtilSubPage, menu = Nothing}
    (MapMode page, TogglePoint) ->
        MapMode
            page
                { subPage = case page.subPage of PointSubPage _ -> NoSubPage; _ -> PointSubPage pointPage
                , menu = Nothing
                }
    (MapMode page, ToggleRoute) ->
        MapMode
            page
                { subPage = case page.subPage of RouteSubPage _ -> NoSubPage; _ -> RouteSubPage routePage
                , menu = Nothing
                }
    (MapMode page, TogglePointMenu) -> PointMenuMode page{menu = Nothing} Nothing
    (MapMode page, ToggleRouteMenu) -> RouteMenuMode page{menu = Nothing} Following
    (MapMode page, AskToDeleteMaps) -> MapMode page{subPage = DeletingMaps}
    (MapMode page, DeleteMaps) -> MapMode page{subPage = UtilSubPage}
    (MapMode page, KeepMaps) -> MapMode page{subPage = UtilSubPage}
    (MapMode page, ToggleLicense) -> LicenseMode page{menu = Nothing}
    (MapMode page, ToggleFrame) -> MapMode page{frame = other page.frame}
    (MapMode page, ToggleGrid) -> MapMode page{grid = other page.grid}
    (MapMode page, Open menu) -> MapMode page{menu = Just menu}
    (MapMode page, CloseMenu) -> MapMode page{menu = Nothing}
    (LicenseMode page, ToggleLicense) -> MapMode page
    (LicenseMode page, ToggleUtil) -> MapMode page{subPage = NoSubPage}
    (PointMenuMode page _, TogglePointMenu) -> MapMode page{subPage = PointSubPage pointPage}
    (PointMenuMode page _, TogglePoint) -> MapMode page{subPage = NoSubPage}
    (PointMenuMode page expanded, Expand index) ->
        PointMenuMode page (if expanded == Just index then Nothing else Just index)
    (PointMenuMode page _, Acquire index) ->
        MapMode page{subPage = PointSubPage (review index pointPage), centering = Loose}
    (RouteMenuMode page _, ToggleRouteMenu) -> MapMode page{subPage = RouteSubPage routePage}
    (RouteMenuMode page _, ToggleRoute) -> MapMode page{subPage = NoSubPage}
    -- Not on these pages.
    (MapMode _, OnPoints _) -> mode
    (MapMode _, OnRoute _) -> mode
    (MapMode _, OnRoutes _) -> mode
    (MapMode _, NextPage) -> mode
    (MapMode _, PageBefore) -> mode
    (MapMode _, Expand _) -> mode
    (MapMode _, Acquire _) -> mode
    (LicenseMode _, _) -> mode
    (PointMenuMode _ _, _) -> mode
    (RouteMenuMode _ _, _) -> mode
    where
        toggled subPage page = page{subPage = if page.subPage == subPage then NoSubPage else subPage, menu = Nothing}
        other = \case Shown -> Hidden; Hidden -> Shown
