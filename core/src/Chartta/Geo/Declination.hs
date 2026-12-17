-- | Magnetic declination from the World Magnetic Model, and magnetic bearings.
module Chartta.Geo.Declination
    ( declinationAt
    , decimalYear
    , declination
    , magneticBearing
    ) where

import Chartta.Geo (Place (..), bearingDegrees)
import Chartta.Geo.Wmm2025 (Coefficient (..), wmmCoefficients, wmmEpoch)
import Data.Fixed (mod')
import Data.Map.Lazy (Map)
import Data.Map.Lazy qualified as Map
import Data.Time (UTCTime (..), diffUTCTime, fromGregorian, toGregorian)

-- | The WGS 84 ellipsoid's semi-major axis, in kilometers.
semiMajorAxis :: Double
semiMajorAxis = 6378.137

-- | The WGS 84 ellipsoid's flattening.
flattening :: Double
flattening = 1 / 298.257223563

-- | The model's reference radius, in kilometers.
referenceRadius :: Double
referenceRadius = 6371.2

-- | The model's highest degree.
degrees :: Int
degrees = 12

-- | The field's components in the geocentric frame.
data Field = Field
    { north :: Double
    , east :: Double
    , down :: Double
    }

-- | The Schmidt semi-normalization factors, by degree and order.
schmidt :: Map (Int, Int) Double
schmidt =
    Map.fromList [((n, m), factor n m) | n <- [0 .. degrees], m <- [0 .. n]]
  where
    factor :: Int -> Int -> Double
    factor 0 _ = 1
    factor n 0 = schmidt Map.! (n - 1, 0) * fromIntegral (2 * n - 1) / fromIntegral n
    factor n m =
        schmidt Map.! (n, m - 1)
            * sqrt (fromIntegral ((n - m + 1) * (if m == 1 then 2 else 1)) / fromIntegral (n + m))

-- | The Gauss-normalized associated Legendre functions of the cosine of a colatitude, each with its derivative by
-- the colatitude, by degree and order.
legendre
    :: Double
    -- ^ The colatitude's cosine.
    -> Double
    -- ^ The colatitude's sine.
    -> Map (Int, Int) (Double, Double)
legendre ct st =
    table
  where
    table = Map.fromList [((n, m), entry n m) | n <- [0 .. degrees], m <- [0 .. n]]
    entry :: Int -> Int -> (Double, Double)
    entry 0 _ = (1, 0)
    entry n m
        | n == m =
            let (p, dp) = table Map.! (n - 1, m - 1)
            in (st * p, st * dp + ct * p)
        | otherwise =
            let k
                    | n > 1 = fromIntegral ((n - 1) * (n - 1) - m * m) / fromIntegral ((2 * n - 1) * (2 * n - 3))
                    | otherwise = 0
                (before, dBefore) = Map.findWithDefault (0, 0) (n - 2, m) table
                (p, dp) = table Map.! (n - 1, m)
            in (ct * p - k * before, ct * dp - st * p - k * dBefore)

-- | The angle from true north to magnetic north, in degrees, east positive.
declinationAt
    :: Double
    -- ^ The geodetic latitude, in degrees.
    -> Double
    -- ^ The longitude, in degrees.
    -> Double
    -- ^ The height above the ellipsoid, in kilometers.
    -> Double
    -- ^ The decimal year.
    -> Double
declinationAt lat lon heightKm year =
    atan2 field.east x * 180 / pi
  where
    rad d = d * pi / 180
    phi = rad lat
    lambda = rad lon

    -- Geodetic to geocentric spherical coordinates.
    e2 = flattening * (2 - flattening)
    rc = semiMajorAxis / sqrt (1 - e2 * sin phi ** 2)
    p = (rc + heightKm) * cos phi
    z = (rc * (1 - e2) + heightKm) * sin phi
    r = sqrt (p * p + z * z)
    phiC = asin (z / r)

    ct = sin phiC
    st = cos phiC
    functions = legendre ct st

    dt = year - wmmEpoch
    field = foldl' add Field{north = 0, east = 0, down = 0} wmmCoefficients
    add :: Field -> Coefficient -> Field
    add sofar c =
        Field
            { north = sofar.north + ar * along * dpnm
            , east = sofar.east + ar * fromIntegral c.m * (g * sinM - h * cosM) * pnm / st
            , down = sofar.down - ar * fromIntegral (c.n + 1) * along * pnm
            }
      where
        factor = schmidt Map.! (c.n, c.m)
        (pnm, dpnm) = functions Map.! (c.n, c.m)
        g = (c.g + dt * c.gDot) * factor
        h = (c.h + dt * c.hDot) * factor
        ar = (referenceRadius / r) ** fromIntegral (c.n + 2)
        cosM = cos (fromIntegral c.m * lambda)
        sinM = sin (fromIntegral c.m * lambda)
        along = g * cosM + h * sinM

    -- Rotated to the geodetic frame; east is unchanged.
    psi = phiC - phi
    x = field.north * cos psi - field.down * sin psi

-- | A time as a decimal year.
decimalYear :: UTCTime -> Double
decimalYear time =
    fromIntegral year + fromRational (toRational (diffUTCTime time start) / toRational (diffUTCTime end start))
  where
    (year, _, _) = toGregorian time.utctDay
    start = UTCTime (fromGregorian year 1 1) 0
    end = UTCTime (fromGregorian (year + 1) 1 1) 0

-- | The declination at a place, on the ground, at a time; see 'declinationAt'.
declination :: Place -> UTCTime -> Double
declination place time = declinationAt place.lat place.lon 0 (decimalYear time)

-- | The bearing from the first place to the second against magnetic north at the first, at a time, in degrees from
-- 0 up to 360: what a compass reads. In Lapland the declination is around 13° east, enough to miss a point by
-- hundreds of meters over a few kilometers walking a true bearing on a compass.
magneticBearing :: Place -> Place -> UTCTime -> Double
magneticBearing a b time = (bearingDegrees a b - declination a time) `mod'` 360
