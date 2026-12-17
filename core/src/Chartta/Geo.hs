-- | Places on the Earth and the geometry between them.
module Chartta.Geo
    ( Place (..)
    , distanceKm
    , pathKm
    , bearingDegrees
    , headingText
    , latLonText
    , circleAround
    ) where

import Chartta.Numeric (fixed, padLeft, roundHalfAway)
import Data.Fixed (mod')
import Data.Text (Text)
import Data.Text qualified as Text

-- | A place on the Earth, held as WGS 84 latitude and longitude.
data Place = Place
    { lat :: Double
    -- ^ North positive.
    , lon :: Double
    -- ^ East positive.
    }
    deriving stock (Eq, Ord, Show)

-- | The mean radius of the Earth, in kilometers.
earthRadiusKm :: Double
earthRadiusKm = 6371.0088

rad :: Double -> Double
rad degrees = degrees * pi / 180

-- | The great-circle distance between two places, in kilometers.
distanceKm :: Place -> Place -> Double
distanceKm a b =
    2 * earthRadiusKm * asin (sqrt h)
  where
    dLat = rad (b.lat - a.lat)
    dLon = rad (b.lon - a.lon)
    h = sin (dLat / 2) ^ (2 :: Int) + cos (rad a.lat) * cos (rad b.lat) * sin (dLon / 2) ^ (2 :: Int)

-- | The length of the straight lines from each place to the next, in kilometers.
pathKm :: [Place] -> Double
pathKm points = sum (zipWith distanceKm points (drop 1 points))

-- | The initial great-circle bearing from the first place to the second, in true degrees, from 0 up to 360.
bearingDegrees :: Place -> Place -> Double
bearingDegrees a b =
    (atan2 y x * 180 / pi) `mod'` 360
  where
    dLon = rad (b.lon - a.lon)
    y = sin dLon * cos (rad b.lat)
    x = cos (rad a.lat) * sin (rad b.lat) - sin (rad a.lat) * cos (rad b.lat) * cos dLon

-- | Degrees as the TSD writes a heading: whole degrees, three digits.
headingText :: Double -> Text
headingText degrees = padLeft 3 '0' (Text.pack (show (roundHalfAway degrees `mod` 360)))

-- | A place as the TSD writes latitude and longitude: hemisphere, whole degrees, and minutes to the hundredth.
latLonText :: Place -> Text
latLonText place = angle place.lat "N" "S" 2 <> " " <> angle place.lon "E" "W" 3

-- | Degrees as hemisphere, whole degrees padded to a count of digits, and minutes to the hundredth.
angle :: Double -> Text -> Text -> Int -> Text
angle degrees positive negative digits =
    (if degrees < 0 then negative else positive) <> whole <> " " <> minutes
  where
    hundredths = roundHalfAway (abs degrees * 6000)
    whole = padLeft digits '0' (Text.pack (show (hundredths `quot` 6000)))
    minutes = fixed 2 (fromIntegral (hundredths `rem` 6000) / 100)

-- | A closed ring of places around a center, for drawing a circle on the map.
circleAround
    :: Place
    -- ^ The center.
    -> Double
    -- ^ The radius, in kilometers.
    -> Int
    -- ^ How many places the ring has before it closes on its first.
    -> [Place]
circleAround center km points =
    ring <> take 1 ring
  where
    kmPerLat = earthRadiusKm * pi / 180
    kmPerLon = kmPerLat * cos (rad center.lat)
    turn i = 2 * pi * fromIntegral i / fromIntegral points
    ring =
        [ Place
            { lat = center.lat + km * cos (turn i) / kmPerLat
            , lon = center.lon + km * sin (turn i) / kmPerLon
            }
        | i <- [0 .. points - 1]
        ]
