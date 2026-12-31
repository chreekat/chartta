-- | Places on the Earth, and what lies between them.
module Chartta.Geo (distanceKm, pathKm, bearingDegrees, headingText, circleAround, latLonText, placeFromText) where

import Control.Monad (guard)
import Data.Char (isDigit)
import Data.Fixed (mod')
import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)
import Text.Read (readMaybe)

import Chartta.Camera (Place (..))

-- | The mean radius of the Earth, in kilometers.
earthRadius :: Double
earthRadius = 6371.0088

radians :: Double -> Double
radians = (* (pi / 180))

-- | Along the great circle.
distanceKm :: Place -> Place -> Double
distanceKm a b = 2 * earthRadius * asin (min 1 (sqrt h))
    where
        h = half (b.lat - a.lat) + cos (radians a.lat) * cos (radians b.lat) * half (b.lon - a.lon)
        half degrees = sin (radians degrees / 2) ** 2

-- | Through all of these.
pathKm :: [Place] -> Double
pathKm places = sum (zipWith distanceKm places (drop 1 places))

-- | Which way the great circle from the first place to the second sets out, in
-- true degrees, from 0 up to 360.
bearingDegrees :: Place -> Place -> Double
bearingDegrees a b = (atan2 east north * 180 / pi) `mod'` 360
    where
        turn = radians (b.lon - a.lon)
        east = sin turn * cos (radians b.lat)
        north =
            cos (radians a.lat) * sin (radians b.lat) - sin (radians a.lat) * cos (radians b.lat) * cos turn

-- | As the TSD writes a heading: whole degrees, three digits.
headingText :: Double -> Text
headingText degrees = Text.justifyRight 3 '0' (Text.pack (show (round degrees `mod` 360 :: Int)))

-- | A closed ring of places this many kilometers from a center.
circleAround :: Place -> Double -> [Place]
circleAround center km = [at (fromIntegral (n `mod` points)) | n <- [0 .. points]]
    where
        points = 48 :: Int
        at n =
            Place
                { lat = center.lat + km * cos (turn n) / perLat
                , lon = center.lon + km * sin (turn n) / (perLat * cos (radians center.lat))
                }
        turn n = 2 * pi * n / fromIntegral points
        perLat = radians earthRadius

-- | As the TSD writes latitude and longitude: hemisphere, whole degrees, and
-- minutes to the hundredth.
latLonText :: Place -> Text
latLonText place = angle 'N' 'S' 2 place.lat <> " " <> angle 'E' 'W' 3 place.lon
    where
        angle positive negative digits degrees =
            Text.singleton (if degrees < 0 then negative else positive)
                <> Text.justifyRight digits '0' (Text.pack (show whole))
                <> " "
                <> Text.pack (showFFloat (Just 2) (fromIntegral hundredths / 100 :: Double) "")
            where
                (whole, hundredths) = (round (abs degrees * 6000) :: Int) `divMod` 6000

-- | The place in a text as 'latLonText' writes it, or as the TSD's keyboard
-- takes it: a hemisphere, whole degrees in 2 or 3 digits, and minutes with a
-- decimal point or as four digits, the last two hundredths. Case and the space
-- between the parts don't matter.
placeFromText :: Text -> Maybe Place
placeFromText text = do
    (lat, rest) <- angle 'N' 'S' 2 90 (Text.toUpper text)
    (lon, end) <- angle 'E' 'W' 3 180 rest
    guard (Text.null (Text.strip end))
    pure Place{lat, lon}
    where
        angle positive negative digits most written = do
            (hemisphere, rest) <- Text.uncons (Text.strip written)
            guard (hemisphere `elem` [positive, negative])
            let (whole, after) = Text.splitAt digits (Text.stripStart rest)
            guard (Text.length whole == digits && Text.all isDigit whole)
            (minutes, end) <- minutesIn (Text.stripStart after)
            guard (minutes < 60)
            degrees <- readMaybe (Text.unpack whole)
            let size = degrees + minutes / 60
            guard (size <= most)
            pure (if hemisphere == negative then -size else size, end)
        minutesIn :: Text -> Maybe (Double, Text)
        minutesIn written = case Text.uncons after of
            Just ('.', more)
                | (parts, end) <- Text.span isDigit more
                , not (Text.null parts)
                , Text.length whole `elem` [1, 2] ->
                    (,end) <$> readMaybe (Text.unpack (whole <> "." <> parts))
            _ | Text.length whole == 4 -> (,after) . (/ 100) <$> readMaybe (Text.unpack whole)
            _ -> Nothing
            where
                (whole, after) = Text.span isDigit written
