-- | The JSON forms of what crosses between the core and a shell.
module Chartta.Wire
    ( eventValue
    , eventFrom
    , effectValue
    , placeValue
    ) where

import Chartta.App (Effect (..), Event (..), Scale (..))
import Chartta.Geo (Place (..))
import Chartta.Modes.Mode (Action)
import Chartta.Store.Settings (Camera (..))
import Chartta.Tracking (Fix (..), LocationEvent (..), LocationTrouble (..))
import Data.Aeson (Object, Value (..), object, (.=))
import Data.Aeson.Types (Pair, Parser, parseMaybe, (.:), (.:?))
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Time (UTCTime)
import Data.Time.Clock.POSIX (posixSecondsToUTCTime, utcTimeToPOSIXSeconds)

-- | An event as a shell sends it. A 'Key''s action is a token good only within one run of the app: a shell
-- sends back what a screen gave it and never makes one up.
eventValue :: Event -> Value
eventValue event = case event of
    Key action -> tagged "key" ["action" .= fromEnum action]
    Tap place touched -> tagged "tap" ["place" .= placeValue place, "waypoint" .= touched]
    Box indexes -> tagged "box" ["waypoints" .= Set.toList indexes]
    Location TrackingStarted -> tagged "trackingStarted" []
    Location (FixEvent fix) -> tagged "fix" ["fix" .= fixValue fix]
    Location (Unavailable Off) -> tagged "locationOff" []
    Location (Unavailable Refused) -> tagged "locationRefused" []
    Tick -> tagged "tick" []
    Checked found -> tagged "checked" ["fix" .= fmap fixValue found]
    Located found -> tagged "located" ["fix" .= fmap fixValue found]
    CameraRest camera ->
        tagged "cameraRest" ["center" .= placeValue camera.center, "zoom" .= camera.zoom, "bearing" .= camera.bearing]
    Scaled scale ->
        tagged "scaled" ["metersPerPixel" .= scale.metersPerPixel, "width" .= scale.width, "height" .= scale.height]
    DragBrightness fraction -> tagged "dragBrightness" ["fraction" .= fraction]
    DragHue fraction -> tagged "dragHue" ["fraction" .= fraction]
    ConfirmDelete -> tagged "confirmDelete" []
    ConfirmRouteDelete -> tagged "confirmRouteDelete" []
    RouteSlot position -> tagged "routeSlot" ["position" .= position]
    RouteMenuPress index -> tagged "routeMenu" ["index" .= index]
    PointInfo index -> tagged "pointInfo" ["waypoint" .= index]
    PointRow index -> tagged "pointRow" ["waypoint" .= index]
    ClearAdvisories -> tagged "clearAdvisories" []
    EnterText text -> tagged "text" ["text" .= text]
    Choose choice -> tagged "choice" ["choice" .= choice]
    Look -> tagged "look" []
  where
    tagged :: Text -> [Pair] -> Value
    tagged name members = object (("type" .= name) : members)

-- | The event a shell sent, if it is one.
eventFrom :: Value -> Maybe Event
eventFrom = parseMaybe $ \value -> case value of
    Object members -> do
        name <- members .: "type"
        parse (name :: Text) members
    _ -> fail "not an object"
  where
    parse :: Text -> Object -> Parser Event
    parse name o = case name of
        "key" -> Key <$> (action =<< o .: "action")
        "tap" -> Tap <$> (place =<< o .: "place") <*> o .:? "waypoint"
        "box" -> Box . Set.fromList <$> o .: "waypoints"
        "trackingStarted" -> pure (Location TrackingStarted)
        "fix" -> Location . FixEvent <$> (fix =<< o .: "fix")
        "locationOff" -> pure (Location (Unavailable Off))
        "locationRefused" -> pure (Location (Unavailable Refused))
        "tick" -> pure Tick
        "checked" -> Checked <$> (traverse fix =<< o .:? "fix")
        "located" -> Located <$> (traverse fix =<< o .:? "fix")
        "cameraRest" -> fmap CameraRest (Camera <$> (place =<< o .: "center") <*> o .: "zoom" <*> o .: "bearing")
        "scaled" -> fmap Scaled (Scale <$> o .: "metersPerPixel" <*> o .: "width" <*> o .: "height")
        "dragBrightness" -> DragBrightness <$> o .: "fraction"
        "dragHue" -> DragHue <$> o .: "fraction"
        "confirmDelete" -> pure ConfirmDelete
        "confirmRouteDelete" -> pure ConfirmRouteDelete
        "routeSlot" -> RouteSlot <$> o .: "position"
        "routeMenu" -> RouteMenuPress <$> o .: "index"
        "pointInfo" -> PointInfo <$> o .: "waypoint"
        "pointRow" -> PointRow <$> o .: "waypoint"
        "clearAdvisories" -> pure ClearAdvisories
        "text" -> EnterText <$> o .: "text"
        "choice" -> Choose <$> o .: "choice"
        "look" -> pure Look
        _ -> fail "not an event"

    action :: Int -> Parser Action
    action token
        | token >= fromEnum (minBound :: Action) && token <= fromEnum (maxBound :: Action) = pure (toEnum token)
        | otherwise = fail "not an action"

    place :: Object -> Parser Place
    place o = Place <$> o .: "lat" <*> o .: "lon"

    fix :: Object -> Parser Fix
    fix o = Fix <$> (place =<< o .: "place") <*> o .: "accuracyM" <*> (fromMillis <$> o .: "atMillis")

-- | An effect as a shell receives it.
effectValue :: Effect -> Value
effectValue effect = case effect of
    FaceNorth -> object ["type" .= ("faceNorth" :: Text)]
    CenterOn place -> object ["type" .= ("centerOn" :: Text), "place" .= placeValue place]
    Locate -> object ["type" .= ("locate" :: Text)]
    CheckFix -> object ["type" .= ("checkFix" :: Text)]

-- | A place, as latitude and longitude in degrees.
placeValue :: Place -> Value
placeValue place = object ["lat" .= place.lat, "lon" .= place.lon]

fixValue :: Fix -> Value
fixValue fix = object ["place" .= placeValue fix.place, "accuracyM" .= fix.accuracyM, "atMillis" .= toMillis fix.at]

toMillis :: UTCTime -> Double
toMillis = (* 1000) . realToFrac . utcTimeToPOSIXSeconds

fromMillis :: Double -> UTCTime
fromMillis = posixSecondsToUTCTime . realToFrac . (/ 1000)
