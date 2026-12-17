-- | The settings and app state the app saves, as stored settings' values.
module Chartta.Store.Settings
    ( Stored (..)
    , Camera (..)
    , Settings (..)
    , settingsFrom
    , valueOr
    , startingMap
    , offLimitsOf
    , settingsDoc
    , settingsChanged
    ) where

import Chartta.Geo (Place (..))
import Chartta.Map.Brightness (minBrightness)
import Chartta.Modes.Mode
    ( Action (..)
    , Bezel (..)
    , Centering (..)
    , Grid (..)
    , MapOrientation (..)
    , MapPage (..)
    , PresentPosition (..)
    , WaypointData (..)
    , initialMapPage
    )
import Chartta.Routes.Navigation (Navigation (..))
import Chartta.Routes.Route (routeNames)
import Control.Monad (guard)
import Data.Aeson (Object, Result (..), Value (..), fromJSON, toJSON)
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Fixed (mod')
import Data.List (elemIndex, find, (!?))
import Data.Maybe (fromMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

-- | A setting as read from the store.
data Stored a
    = -- | Nothing stored: the app's default holds, and the app may change it.
      Absent
    | -- | A value this build understands, which the app may change.
      Known a
    | -- | A value this build does not understand, likely a newer build's: the app leaves it alone, doing without
      -- what it sets.
      NotUnderstood
    deriving stock (Eq, Show)

-- | The map's camera as saved.
data Camera = Camera
    { center :: Place
    , zoom :: Double
    -- ^ How far in it is zoomed, as MapLibre's zoom level.
    , bearing :: Double
    -- ^ Which way it faces, in degrees clockwise from north.
    }
    deriving stock (Eq, Show)

-- | What the app saves beyond its navigation data, as read.
data Settings = Settings
    { hue :: Stored Double
    , brightness :: Stored Double
    , orientation :: Stored MapOrientation
    , centering :: Stored Centering
    , presentPosition :: Stored PresentPosition
    , waypointData :: Stored WaypointData
    , bezel :: Stored Bezel
    , grid :: Stored Grid
    , camera :: Stored Camera
    , currentRoute :: Stored Int
    -- ^ The current route's place among the routes.
    , navigation :: Stored Navigation
    }
    deriving stock (Eq, Show)

-- Note [Stored names]
-- ~~~~~~~~~~~~~~~~~~~
-- The stored names of the options' values are fixed, whatever the code calls the values.

-- See Note [Stored names]
orientationName :: MapOrientation -> Text
orientationName = \case
    NorthUp -> "north-up"
    FreeOrientation -> "free"

-- See Note [Stored names]
centeringName :: Centering -> Text
centeringName = \case
    FreeCentering -> "free"
    Following -> "following"

-- See Note [Stored names]
presentPositionName :: PresentPosition -> Text
presentPositionName = \case
    PresentPositionShown -> "shown"
    PresentPositionHidden -> "hidden"

-- See Note [Stored names]
waypointDataName :: WaypointData -> Text
waypointDataName = \case
    WaypointDataShown -> "shown"
    WaypointDataHidden -> "hidden"

-- See Note [Stored names]
bezelName :: Bezel -> Text
bezelName = \case
    BezelShown -> "shown"
    BezelHidden -> "hidden"

-- See Note [Stored names]
gridName :: Grid -> Text
gridName = \case
    GridShown -> "shown"
    GridHidden -> "hidden"

-- | The settings among stored values; keys this build does not know are ignored.
settingsFrom :: Object -> Settings
settingsFrom stored =
    Settings
        { hue = setting "hue" $ \value -> do
            degrees <- number value
            guard (degrees >= 0 && degrees < 360)
            Just degrees
        , brightness = setting "brightness" $ \value -> do
            level <- number value
            guard (level >= minBrightness && level <= 1)
            Just level
        , orientation = setting "orientation" (choice orientationName)
        , centering = setting "centering" (choice centeringName)
        , presentPosition = setting "presentPosition" (choice presentPositionName)
        , waypointData = setting "waypointData" (choice waypointDataName)
        , bezel = setting "bezel" (choice bezelName)
        , grid = setting "grid" (choice gridName)
        , camera = setting "camera" cameraFrom
        , currentRoute = setting "currentRoute" $ \case
            String name -> elemIndex name routeNames
            _ -> Nothing
        , navigation = setting "navigation" navigationFrom
        }
  where
    setting :: Key -> (Value -> Maybe a) -> Stored a
    setting key decode = case KeyMap.lookup key stored of
        Nothing -> Absent
        Just value -> maybe NotUnderstood Known (decode value)

-- | The number a stored value is, if it is one.
number :: Value -> Maybe Double
number value = case (value, fromJSON value) of
    (Number _, Success x) -> Just x
    _ -> Nothing

-- | The whole number a stored value is, if it is one.
whole :: Value -> Maybe Int
whole value = case (value, fromJSON value) of
    (Number _, Success n) -> Just n
    _ -> Nothing

-- | A member that may be null or absent, for none: what it decodes to, or 'Nothing' where it does not decode.
orNone :: (Value -> Maybe a) -> Maybe Value -> Maybe (Maybe a)
orNone decode = \case
    Nothing -> Just Nothing
    Just Null -> Just Nothing
    Just value -> Just <$> decode value

-- | A stored place: its latitude and longitude, in degrees.
placeFrom :: Value -> Maybe Place
placeFrom = \case
    Object members -> do
        lat <- KeyMap.lookup "lat" members >>= number
        lon <- KeyMap.lookup "lon" members >>= number
        guard (abs lat <= 90 && abs lon <= 180)
        Just Place{lat, lon}
    _ -> Nothing

-- | A stored navigation: the leg, and the direct route's waypoint and the origin, each none when null or absent.
navigationFrom :: Value -> Maybe Navigation
navigationFrom = \case
    Object members -> do
        leg <- KeyMap.lookup "leg" members >>= whole
        guard (leg >= 0)
        direct <- orNone whole (KeyMap.lookup "direct" members)
        origin <- orNone placeFrom (KeyMap.lookup "origin" members)
        Just Navigation{leg, direct, origin}
    _ -> Nothing

-- | The option a stored value names.
choice
    :: (Bounded a, Enum a)
    => (a -> Text)
    -- ^ An option's stored name.
    -> Value
    -> Maybe a
choice name = \case
    String text -> find ((== text) . name) [minBound ..]
    _ -> Nothing

-- | A stored camera: its center and zoom, and its bearing, north when absent.
cameraFrom :: Value -> Maybe Camera
cameraFrom value = case value of
    Object members -> do
        center <- placeFrom value
        zoom <- KeyMap.lookup "zoom" members >>= number
        guard (zoom >= 0 && zoom <= 25)
        bearing <- fromMaybe 0 <$> orNone number (KeyMap.lookup "bearing" members)
        guard (not (isInfinite bearing))
        Just Camera{center, zoom, bearing}
    _ -> Nothing

-- | A setting's value where it is known, else a fallback.
valueOr
    :: Stored a
    -> a
    -- ^ The fallback.
    -> a
valueOr stored fallback = case stored of
    Known value -> value
    Absent -> fallback
    NotUnderstood -> fallback

-- | The map page the app opens on: the main page, with its options as the settings have them, and their defaults
-- where they have none.
startingMap :: Settings -> MapPage
startingMap settings =
    MapPage
        { orientation = valueOr settings.orientation initialMapPage.orientation
        , centering = valueOr settings.centering initialMapPage.centering
        , subPage = initialMapPage.subPage
        , menu = initialMapPage.menu
        , presentPosition = valueOr settings.presentPosition initialMapPage.presentPosition
        , waypointData = valueOr settings.waypointData initialMapPage.waypointData
        , bezel = valueOr settings.bezel initialMapPage.bezel
        , grid = valueOr settings.grid initialMapPage.grid
        }

-- | Whether a setting is held in a form this build does not understand.
notUnderstood :: Stored a -> Bool
notUnderstood = \case
    NotUnderstood -> True
    Known _ -> False
    Absent -> False

-- | The actions that would change a setting held in a form this build does not understand. The camera has none:
-- the map moves anyway, and the camera is just not saved.
offLimitsOf :: Settings -> Set Action
offLimitsOf settings =
    Set.fromList
        [ action
        | (True, action) <-
            [ (notUnderstood settings.hue, OpenHueMenu)
            , (notUnderstood settings.brightness, OpenBrightnessMenu)
            , (notUnderstood settings.orientation, ToggleNorthUp)
            , (notUnderstood settings.centering, ToggleCenter)
            , (notUnderstood settings.presentPosition, TogglePresentPosition)
            , (notUnderstood settings.waypointData, ToggleWaypointData)
            , (notUnderstood settings.bezel, ToggleBezel)
            , (notUnderstood settings.grid, ToggleGrid)
            ]
        ]

-- | The app's settings as stored settings' values, what navigation lacks null.
settingsDoc
    :: Double
    -- ^ The chrome's hue.
    -> Double
    -- ^ The map's brightness.
    -> MapPage
    -- ^ The map page, for its options.
    -> Maybe Camera
    -- ^ The map's camera, once known.
    -> Int
    -- ^ The current route's place among the routes.
    -> Navigation
    -> Object
settingsDoc hue brightness page camera currentRoute navigation =
    KeyMap.fromList $
        [ ("hue", toJSON hue)
        , ("brightness", toJSON brightness)
        , ("orientation", String (orientationName page.orientation))
        , ("centering", String (centeringName page.centering))
        , ("presentPosition", String (presentPositionName page.presentPosition))
        , ("waypointData", String (waypointDataName page.waypointData))
        , ("bezel", String (bezelName page.bezel))
        , ("grid", String (gridName page.grid))
        , ("currentRoute", maybe Null String (routeNames !? currentRoute))
        ,
            ( "navigation"
            , Object . KeyMap.fromList $
                [ ("leg", toJSON navigation.leg)
                , ("direct", maybe Null toJSON navigation.direct)
                , ("origin", maybe Null placeDoc navigation.origin)
                ]
            )
        ]
            <> [ ( "camera"
                 , Object . KeyMap.fromList $
                    [ ("lat", toJSON view.center.lat)
                    , ("lon", toJSON view.center.lon)
                    , ("zoom", toJSON view.zoom)
                    , ("bearing", toJSON (view.bearing `mod'` 360))
                    ]
                 )
               | Just view <- [camera]
               ]
  where
    placeDoc place = Object (KeyMap.fromList [("lat", toJSON place.lat), ("lon", toJSON place.lon)])

-- | The values that differ between two states of the settings, but none of a setting not understood when read:
-- what a save writes.
settingsChanged
    :: Settings
    -- ^ The settings as read.
    -> Object
    -- ^ The settings' values before.
    -> Object
    -- ^ The settings' values after.
    -> Object
settingsChanged asRead before after =
    KeyMap.filterWithKey changed after
  where
    changed key value = key `Set.notMember` locked && value /= fromMaybe Null (KeyMap.lookup key before)
    locked =
        Set.fromList
            [ key
            | (key, True) <-
                [ ("hue" :: Key, notUnderstood asRead.hue)
                , ("brightness", notUnderstood asRead.brightness)
                , ("orientation", notUnderstood asRead.orientation)
                , ("centering", notUnderstood asRead.centering)
                , ("presentPosition", notUnderstood asRead.presentPosition)
                , ("waypointData", notUnderstood asRead.waypointData)
                , ("bezel", notUnderstood asRead.bezel)
                , ("grid", notUnderstood asRead.grid)
                , ("camera", notUnderstood asRead.camera)
                , ("currentRoute", notUnderstood asRead.currentRoute)
                , ("navigation", notUnderstood asRead.navigation)
                ]
            ]
