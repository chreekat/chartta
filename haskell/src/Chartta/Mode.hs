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
    , mapPage
    , mapOf
    , inUtil
    , pointPageIn
    , onPointPage
    , showsPosition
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
    , reviewed
    )
import Chartta.Points (Points, Waypoint (..), indexText, typeName)

data Mode
    = MapMode MapPage
    | -- | The licenses, a page of its own over the map that it returns to.
      LicenseMode MapPage
    deriving (Eq, Show)

data MapPage = MapPage
    { orientation :: Orientation
    , centering :: Centering
    , subPage :: SubPage
    , menu :: Maybe Menu
    , position :: Visibility
      -- ^ The window that says where the phone is.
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
    | ToggleShow
    | ToggleUtil
    | TogglePoint
    | OnPoints PointAction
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

-- | The side columns' slots top down, and the bottom row's four left to
-- right. A column can end early.
data SoftKeys = SoftKeys
    { left, right, bottom :: [Maybe SoftKey]
    }
    deriving (Eq, Show)

-- | The centering key's label, drawn as crosshairs.
centerMark :: Text
centerMark = "⌖"

-- | The map alone, as it is at first.
mapPage :: MapPage
mapPage =
    MapPage
        { orientation = NorthUp
        , centering = Loose
        , subPage = NoSubPage
        , menu = Nothing
        , position = Hidden
        , frame = Shown
        , grid = Shown
        }

-- | The map that a mode shows or returns to.
mapOf :: Mode -> MapPage
mapOf = \case
    MapMode page -> page
    LicenseMode page -> page

-- | Whether the window that says where the phone is has its place.
showsPosition :: Mode -> Bool
showsPosition = \case
    MapMode page -> page.position == Shown && page.subPage `elem` [NoSubPage, ShowSubPage]
    LicenseMode _ -> False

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

-- | A mode's keys, disabled where their action is one of these.
softKeys :: Set Action -> Points -> Mode -> SoftKeys
softKeys offLimits points mode =
    SoftKeys{left = known <$> keys.left, right = known <$> keys.right, bottom = known <$> keys.bottom}
    where
        keys = case mode of
            MapMode page -> mapKeys points page
            LicenseMode _ ->
                SoftKeys
                    { left = []
                    , right = []
                    , bottom =
                        [ Nothing
                        , Just (SoftKey "LICENSE" SubPage Boxed ToggleLicense)
                        , Nothing
                        , Just (SoftKey "UTIL" SubPage Partial ToggleUtil)
                        ]
                    }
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
                , Nothing
                , Just (SoftKey "HUE" Nowhere Plain (Open HueMenu))
                ]
            (_, UtilSubPage) -> [Nothing, Nothing, Nothing, Just (SoftKey "DELETE\nMAPS" Nowhere Plain AskToDeleteMaps)]
            (_, PointSubPage it) -> pointKeys points it
            -- In place of L3 and L4, as on the TSD.
            (_, DeletingMaps) ->
                [ Nothing
                , Nothing
                , Just (SoftKey "YES" Nowhere Plain DeleteMaps)
                , Just (SoftKey "NO" Nowhere Plain KeepMaps)
                ]
        , right =
            if page.menu == Just ZoomMenu
                then []
                else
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
        , bottom =
            [ Nothing
            , Just $
                if inUtil page
                    then SoftKey "LICENSE" SubPage Plain ToggleLicense
                    else SoftKey "POINT" SubPage (boxedIf inPoint) TogglePoint
            , Nothing
            , Just (SoftKey "UTIL" SubPage (boxedIf (inUtil page)) ToggleUtil)
            ]
        }
    where
        inPoint = case page.subPage of PointSubPage _ -> True; _ -> False
        showKey = SoftKey "SHOW" SubPage (boxedIf (page.subPage == ShowSubPage)) ToggleShow
        boxedIf on = if on then Boxed else Plain

-- | The keys at the left of the POINT sub-page.
pointKeys :: Points -> PointPage -> [Maybe SoftKey]
pointKeys points page = case page.format of
    Reviewing asking ->
        [ Just (pointKey asking)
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
        Just (pointKey asking)
            : Nothing
            : answers (case asking of Quiet -> Plain; AskingPoint -> Disabled) Plain
    DeletingMany _ -> Nothing : Nothing : answers Plain Boxed
    where
        key label display action = SoftKey label Nowhere display (OnPoints action)
        pointKey asking =
            key
                (Text.intercalate "\n" ("POINT>" : [indexText index | Just index <- [reviewed page]]))
                (case asking of Quiet -> Plain; AskingPoint -> Entering)
                ToggleAsking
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

-- | The points and the mode after a key press. Another page or sub-page closes an open menu.
press :: Action -> (Points, Mode) -> (Points, Mode)
press action (points, mode) = case (mode, action) of
    (MapMode page@MapPage{subPage = PointSubPage it}, OnPoints act) ->
        let (points', it') = pressPoint act (points, it) in (points', MapMode page{subPage = PointSubPage it'})
    _ -> (points, pressed action mode)

-- | What a key that leaves the points alone does.
pressed :: Action -> Mode -> Mode
pressed action mode = case (mode, action) of
    (MapMode _, OnPoints _) -> mode
    (MapMode page, ToggleNorthUp) ->
        MapMode page{orientation = case page.orientation of NorthUp -> Free; Free -> NorthUp}
    (MapMode page, ToggleCenter) ->
        MapMode page{centering = case page.centering of Loose -> OnPosition; OnPosition -> Loose}
    (MapMode page, TogglePosition) -> MapMode page{position = other page.position}
    (MapMode page, ToggleShow) -> MapMode (toggled ShowSubPage page)
    (MapMode page, ToggleUtil) ->
        MapMode page{subPage = if inUtil page then NoSubPage else UtilSubPage, menu = Nothing}
    (MapMode page, TogglePoint) ->
        MapMode
            page
                { subPage = case page.subPage of PointSubPage _ -> NoSubPage; _ -> PointSubPage pointPage
                , menu = Nothing
                }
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
    -- Not on this page.
    (LicenseMode _, _) -> mode
    where
        toggled subPage page = page{subPage = if page.subPage == subPage then NoSubPage else subPage, menu = Nothing}
        other = \case Shown -> Hidden; Hidden -> Shown
