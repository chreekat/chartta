-- | How the route is marked on the map: how bright its line is, and the chevrons that show which way it runs.
module Chartta.Map.RouteMarks
    ( LineIntensity (..)
    , alpha
    , routeIntensity
    , Chevron (..)
    , legChevrons
    ) where

import Chartta.Geo (Place (..))

-- | How bright a route's line is drawn.
data LineIntensity = Full | Partial
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | An intensity as a fraction of the ink.
alpha :: LineIntensity -> Double
alpha intensity = case intensity of
    Full -> 1
    Partial -> 0.5

-- | How bright the current route is drawn: full, or partial while a direct route takes the full intensity.
routeIntensity
    :: Maybe Int
    -- ^ The point a direct route leads to, if there is one.
    -> LineIntensity
routeIntensity direct = case direct of
    Just _ -> Partial
    Nothing -> Full

-- | A mark that shows which way a leg runs.
data Chevron = Chevron
    { at :: Place
    , heading :: Double
    -- ^ In radians clockwise from up.
    }
    deriving stock (Eq, Show)

-- | A chevron halfway along each leg of the route through the places, pointing the direction of the leg on a
-- north-up Web Mercator map.
legChevrons :: [Place] -> [Chevron]
legChevrons points = zipWith (\a b -> Chevron{at = midway a b, heading = heading a b}) points (drop 1 points)

-- | A place's height on the Web Mercator map, up positive, in radians.
mercatorY :: Place -> Double
mercatorY p = log (tan (pi / 4 + p.lat * pi / 360))

-- | Halfway between two places on the Web Mercator map.
midway :: Place -> Place -> Place
midway a b =
    Place
        { lat = (2 * atan (exp ((mercatorY a + mercatorY b) / 2)) - pi / 2) * 180 / pi
        , lon = (a.lon + b.lon) / 2
        }

-- | The direction from the first place to the second on a north-up Web Mercator map.
heading :: Place -> Place -> Double
heading a b = atan2 ((b.lon - a.lon) * pi / 180) (mercatorY b - mercatorY a)
