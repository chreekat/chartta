-- | What the display says of a point under review.
module Chartta.Review (reviewLines, routeLines, nextLines, eteText) where

import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)

import Chartta.Camera (Place)
import Chartta.Clock (Clock, clockText)
import Chartta.Declination (magneticBearing)
import Chartta.Geo (distanceKm, headingText, latLonText, pathKm)
import Chartta.Points (Waypoint (..), indexText, typeCode)

-- | Three lines in the TSD's columns: the point's number, type and label,
-- and the planned time to it and of arrival; its magnetic bearing and
-- distance; its coordinates, and its elevation in meters. Blank are those
-- that need the phone's place while that isn't known, and the elevation
-- likewise.
reviewLines :: Clock -> Maybe Place -> Maybe Double -> Int -> Waypoint -> [Text]
reviewLines clock here elevation index waypoint =
    [ headline clock km index waypoint
    , right (columns - 9) ((\from -> headingText (magneticBearing clock from waypoint.place) <> "°M") <$> here)
        <> right 9 (distanceText <$> km)
    , Text.justifyLeft (columns - 9) ' ' (latLonText waypoint.place)
        <> right 9 ((\meters -> Text.pack (show (round meters :: Int)) <> " M") <$> elevation)
    ]
    where
        km = (`distanceKm` waypoint.place) <$> here

-- | What of that the TSD says on its ROUTE sub-page, the distance and times
-- being along the route: through these places on the way.
routeLines :: Clock -> Maybe Place -> [Place] -> Int -> Waypoint -> [Text]
routeLines clock here on index waypoint =
    [headline clock km index waypoint, right columns (distanceText <$> km), right columns Nothing]
    where
        km = (\from -> pathKm ([from] <> on <> [waypoint.place])) <$> here

-- | How wide a review is, in characters.
columns :: Int
columns = 35

right :: Int -> Maybe Text -> Text
right wide = Text.justifyRight wide ' ' . maybe "" id

distanceText :: Double -> Text
distanceText km = Text.pack (showFFloat (Just 1) km " KM")

-- | A review's first line, for a point that is this many kilometers away.
headline :: Clock -> Maybe Double -> Int -> Waypoint -> Text
headline clock km index waypoint =
    Text.justifyLeft 16 ' ' (Text.unwords [indexText index, typeCode waypoint.kind, maybe "" id waypoint.label])
        <> right (columns - 16) ((\ete -> "ETE " <> eteText ete <> " ETA " <> clockText clock ete) . plannedEte <$> km)

-- | The same for a point to come with this number: the rest isn't known yet.
nextLines :: Int -> [Text]
nextLines index = Text.justifyLeft columns ' ' <$> [indexText index <> " ...", "", ""]

-- | How long these kilometers should take, in seconds, at 4 km/h.
plannedEte :: Double -> Double
plannedEte km = fromIntegral (round (km / 4 * 3600) :: Int)

-- | As the TSD shows it: HH:MM from five minutes on, M:SS under.
eteText :: Double -> Text
eteText seconds
    | whole >= 300 = two (whole `div` 3600) <> ":" <> two (whole `div` 60 `mod` 60)
    | otherwise = Text.pack (show (whole `div` 60)) <> ":" <> two (whole `mod` 60)
    where
        whole = floor seconds :: Int
        two = Text.justifyRight 2 '0' . Text.pack . show
