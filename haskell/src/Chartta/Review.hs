-- | What the display says of a point under review.
module Chartta.Review (reviewLines, nextLines) where

import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)

import Chartta.Camera (Place)
import Chartta.Clock (Clock, clockText)
import Chartta.Declination (magneticBearing)
import Chartta.Geo (distanceKm, headingText, latLonText)
import Chartta.Points (Waypoint (..), indexText, typeCode)

-- | Three lines in the TSD's columns: the point's number, type and label,
-- and the planned time to it and of arrival; its magnetic bearing and
-- distance; its coordinates, and its elevation in meters. Blank are those
-- that need the phone's place while that isn't known, and the elevation
-- likewise.
reviewLines :: Clock -> Maybe Place -> Maybe Double -> Int -> Waypoint -> [Text]
reviewLines clock here elevation index waypoint =
    [ Text.justifyLeft 16 ' ' (Text.unwords [indexText index, typeCode waypoint.kind, maybe "" id waypoint.label])
        <> right (columns - 16) (("ETE " <> eteText ete <> " ETA " <> clockText clock ete) <$ here)
    , right (columns - 9) ((\from -> headingText (magneticBearing clock from waypoint.place) <> "°M") <$> here)
        <> right 9 ((\_ -> number 1 km <> " KM") <$> here)
    , Text.justifyLeft (columns - 9) ' ' (latLonText waypoint.place) <> right 9 ((<> " M") . number 0 <$> elevation)
    ]
    where
        columns = 35
        right wide = Text.justifyRight wide ' ' . maybe "" id
        km = maybe 0 (`distanceKm` waypoint.place) here
        ete = plannedEte km
        number :: Int -> Double -> Text
        number 0 value = Text.pack (show (round value :: Int))
        number places value = Text.pack (showFFloat (Just places) value "")

-- | The same for a point to come with this number: the rest isn't known yet.
nextLines :: Int -> [Text]
nextLines index = Text.justifyLeft 35 ' ' <$> [indexText index <> " ...", "", ""]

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
