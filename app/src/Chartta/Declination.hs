-- | Where a compass points, by the World Magnetic Model.
module Chartta.Declination (declinationAt, declination, magneticBearing) where

import Data.Fixed (mod')
import Data.Map.Lazy (Map)
import Data.Map.Lazy qualified as Map

import Chartta.Camera (Place (..))
import Chartta.Clock (Clock, decimalYear)
import Chartta.Geo (bearingDegrees)
import Chartta.MagneticModel (Term (..), epoch, terms)

-- | The angle from true north to magnetic north at a place, this many
-- kilometers above the WGS 84 ellipsoid, in a decimal year: degrees, east
-- positive.
declinationAt :: Double -> Double -> Place -> Double
declinationAt year height place = atan2 east (north * cos psi - down * sin psi) * 180 / pi
    where
        phi = place.lat * pi / 180
        lambda = place.lon * pi / 180

        -- The geocentric latitude, and the distance from the Earth's middle.
        flattening = 1 / 298.257223563
        e2 = flattening * (2 - flattening)
        across = 6378.137 / sqrt (1 - e2 * sin phi ** 2)
        p = (across + height) * cos phi
        z = (across * (1 - e2) + height) * sin phi
        r = sqrt (p * p + z * z)
        phiC = asin (z / r)
        -- From the geocentric frame to the geodetic one.
        psi = phiC - phi

        (north, east, down) = foldl add (0, 0, 0) terms
        add (n', e', d') (Term n m g h yearlyG yearlyH) =
            ( n' + size * along * slope
            , e' + size * order * (g' * sin (order * lambda) - h' * cos (order * lambda)) * value / cos phiC
            , d' - size * fromIntegral (n + 1) * along * value
            )
            where
                order = fromIntegral m
                g' = g + (year - epoch) * yearlyG
                h' = h + (year - epoch) * yearlyH
                along = g' * cos (order * lambda) + h' * sin (order * lambda)
                size = (6371.2 / r) ^ (n + 2)
                (value, slope) = Map.findWithDefault (0, 0) (n, m) functions
        functions = legendre phiC

-- | The associated Legendre functions of the sine of a latitude, by degree
-- and order, Schmidt semi-normalized, each with its derivative by colatitude.
legendre :: Double -> Map (Int, Int) (Double, Double)
legendre latitude = Map.mapWithKey (\at (value, slope) -> (value * schmidt at, slope * schmidt at)) gauss
    where
        ct = sin latitude
        st = cos latitude
        orders = [(n, m) | n <- [0 .. 12], m <- [0 .. n]]
        -- Lazy: each is made of ones before it.
        gauss = Map.fromDistinctAscList [(at, function at) | at <- orders]
        before at = Map.findWithDefault (0, 0) at gauss
        function (0, 0) = (1, 0)
        function (n, m)
            | n == m =
                let (value, slope) = before (n - 1, m - 1)
                 in (st * value, st * slope + ct * value)
            | otherwise =
                let (value, slope) = before (n - 1, m)
                    (value', slope') = before (n - 2, m)
                    k = ratio ((n - 1) * (n - 1) - m * m) ((2 * n - 1) * (2 * n - 3))
                 in (ct * value - k * value', ct * slope - st * value - k * slope')
        schmidt (n, m) =
            product [ratio (2 * i - 1) i | i <- [1 .. n]]
                * product [sqrt (ratio ((n - i + 1) * (if i == 1 then 2 else 1)) (n + i)) | i <- [1 .. m]]
        ratio :: Int -> Int -> Double
        ratio a b = fromIntegral a / fromIntegral b

-- | On the ground.
declination :: Clock -> Place -> Double
declination clock = declinationAt (decimalYear clock) 0

-- | What a compass at the first place reads toward the second, from 0 up to
-- 360. In Lapland a true bearing would miss by 13 degrees.
magneticBearing :: Clock -> Place -> Place -> Double
magneticBearing clock from to = (bearingDegrees from to - declination clock from) `mod'` 360
