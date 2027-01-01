-- | The settings the app saves, as the values that the store has.
module Chartta.Settings
    ( Settings (..)
    , Stored (..)
    , settingsFrom
    , settingsDoc
    , settingsChanged
    , valueOr
    , startingPage
    , offLimitsOf
    )
where

import Data.Aeson (Value (..), object, toJSON, withObject, (.:), (.:?), (.=))
import Data.Aeson.Types (Parser, parseJSON, parseMaybe)
import Data.Fixed (mod')
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Camera (Camera (..), Place (..))
import Chartta.Look (minBrightness)
import Chartta.Mode (Action (..), Centering (..), MapPage (..), Menu (..), Orientation (..), Visibility (..), mapPage)
import Chartta.Routes (Navigation (..), routeNames)

-- | A setting as the store has it.
data Stored a
    = Absent
    | Known a
    | -- | Likely a newer build's: the app leaves it alone, and does without.
      NotUnderstood
    deriving (Eq, Show)

data Settings = Settings
    { hue :: Stored Double
    , brightness :: Stored Double
    , orientation :: Stored Orientation
    , centering :: Stored Centering
    , position :: Stored Visibility
    , ahead :: Stored Visibility
    , frame :: Stored Visibility
    , grid :: Stored Visibility
    , camera :: Stored Camera
    , currentRoute :: Stored Text
    , navigation :: Stored Navigation
    }
    deriving (Eq, Show)

-- | What the store calls each value, whatever the code does.
named :: Orientation -> Text
named = \case NorthUp -> "north-up"; Free -> "free"

centered :: Centering -> Text
centered = \case Loose -> "free"; OnPosition -> "following"

visible :: Visibility -> Text
visible = \case Shown -> "shown"; Hidden -> "hidden"

-- | The settings among those stored.
settingsFrom :: Map Text Value -> Settings
settingsFrom stored =
    Settings
        { hue = setting "hue" (within (\n -> n >= 0 && n < 360))
        , brightness = setting "brightness" (within (\n -> n >= minBrightness && n <= 1))
        , orientation = setting "orientation" (oneOf named)
        , centering = setting "centering" (oneOf centered)
        , position = setting "presentPosition" (oneOf visible)
        , ahead = setting "waypointData" (oneOf visible)
        , frame = setting "bezel" (oneOf visible)
        , grid = setting "grid" (oneOf visible)
        , camera = setting "camera" cameraFrom
        , currentRoute =
            setting
                "currentRoute"
                ( \value ->
                    parseJSON value >>= \name -> if name `elem` routeNames then pure name else fail "another route"
                )
        , navigation = setting "navigation" navigationFrom
        }
    where
        setting :: Text -> (Value -> Parser a) -> Stored a
        setting key parser = maybe Absent (maybe NotUnderstood Known . parseMaybe parser) (Map.lookup key stored)
        oneOf name value = do
            text <- parseJSON value
            maybe (fail "another value") pure (lookup text [(name option, option) | option <- [minBound ..]])

within :: (Double -> Bool) -> Value -> Parser Double
within good value = do
    -- Else null would be read as not a number.
    n <- case value of Number _ -> parseJSON value; _ -> fail "not a number"
    if good n then pure n else fail "out of range"

-- | It faces north when it doesn't say.
cameraFrom :: Value -> Parser Camera
cameraFrom = withObject "camera" $ \o -> do
    center <- placeFrom (Object o)
    zoom <- within (\z -> z >= 0 && z <= 25) =<< o .: "zoom"
    bearing <- maybe (pure 0) (within (const True)) =<< o .:? "bearing"
    pure Camera{center, zoom, bearing}

placeFrom :: Value -> Parser Place
placeFrom = withObject "place" $ \o -> do
    lat <- within ((<= 90) . abs) =<< o .: "lat"
    lon <- within ((<= 180) . abs) =<< o .: "lon"
    pure Place{lat, lon}

navigationFrom :: Value -> Parser Navigation
navigationFrom = withObject "navigation" $ \o -> do
    leg <- o .: "leg"
    direct <- o .:? "direct"
    origin <- traverse placeFrom =<< o .:? "origin"
    if leg >= 0 then pure Navigation{leg, direct, origin} else fail "out of range"

valueOr :: a -> Stored a -> a
valueOr fallback = \case
    Known value -> value
    Absent -> fallback
    NotUnderstood -> fallback

-- | The map that the app opens on: the main page, with its options as they
-- were left.
startingPage :: Settings -> MapPage
startingPage settings =
    MapPage
        { orientation = valueOr mapPage.orientation settings.orientation
        , centering = valueOr mapPage.centering settings.centering
        , subPage = mapPage.subPage
        , menu = mapPage.menu
        , position = valueOr mapPage.position settings.position
        , ahead = valueOr mapPage.ahead settings.ahead
        , frame = valueOr mapPage.frame settings.frame
        , grid = valueOr mapPage.grid settings.grid
        }

-- | The actions that would change a setting that this build doesn't
-- understand. The camera has none: the map moves anyway, and that isn't saved.
offLimitsOf :: Settings -> Set Action
offLimitsOf settings =
    Set.fromList $
        [Open HueMenu | settings.hue == NotUnderstood]
            <> [Open BrightnessMenu | settings.brightness == NotUnderstood]
            <> [ToggleNorthUp | settings.orientation == NotUnderstood]
            <> [ToggleCenter | settings.centering == NotUnderstood]
            <> [TogglePosition | settings.position == NotUnderstood]
            <> [ToggleAhead | settings.ahead == NotUnderstood]
            <> [ToggleFrame | settings.frame == NotUnderstood]
            <> [ToggleGrid | settings.grid == NotUnderstood]

-- | The settings as the store has them.
settingsDoc :: Double -> Double -> MapPage -> Camera -> Text -> Navigation -> Map Text Value
settingsDoc hue brightness page camera currentRoute navigation =
    Map.fromList
        [ ("hue", toJSON hue)
        , ("brightness", toJSON brightness)
        , ("orientation", toJSON (named page.orientation))
        , ("centering", toJSON (centered page.centering))
        , ("presentPosition", toJSON (visible page.position))
        , ("waypointData", toJSON (visible page.ahead))
        , ("bezel", toJSON (visible page.frame))
        , ("grid", toJSON (visible page.grid))
        , ("currentRoute", toJSON currentRoute)
        , ( "navigation"
          , object
                [ "leg" .= navigation.leg
                , "direct" .= navigation.direct
                , "origin" .= fmap (\place -> object ["lat" .= place.lat, "lon" .= place.lon]) navigation.origin
                ]
          )
        , ( "camera"
          , object
                [ "lat" .= camera.center.lat
                , "lon" .= camera.center.lon
                , "zoom" .= camera.zoom
                , "bearing" .= (camera.bearing `mod'` 360)
                ]
          )
        ]

-- | What a save writes: what is new since the last one, but nothing that
-- this build did not understand when it read it.
settingsChanged :: Settings -> Map Text Value -> Map Text Value -> Map Text Value
settingsChanged asRead before after =
    Map.filterWithKey (\key value -> key `Set.notMember` foreign' && Map.lookup key before /= Just value) after
    where
        foreign' =
            Set.fromList $
                [key | (key, NotUnderstood) <- [("hue", asRead.hue), ("brightness", asRead.brightness)]]
                    <> ["orientation" | asRead.orientation == NotUnderstood]
                    <> [ key
                       | (key, NotUnderstood) <-
                            [ ("presentPosition", asRead.position)
                            , ("waypointData", asRead.ahead)
                            , ("bezel", asRead.frame)
                            , ("grid", asRead.grid)
                            ]
                       ]
                    <> ["centering" | asRead.centering == NotUnderstood]
                    <> ["currentRoute" | asRead.currentRoute == NotUnderstood]
                    <> ["navigation" | asRead.navigation == NotUnderstood]
                    <> ["camera" | asRead.camera == NotUnderstood]
