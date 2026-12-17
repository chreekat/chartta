-- | Fitting marks on the map into a window, as MapLibre's zoom levels and Web Mercator projection lay them out.
module Chartta.Map.Fit
    ( Mark (..)
    , Fit (..)
    , fitMarks
    ) where

import Chartta.Geo (Place (..))
import Data.List.NonEmpty (NonEmpty)

-- | A mark drawn at a place: how far it reaches from the place, in logical pixels, on each side.
data Mark = Mark
    { at :: Place
    , left :: Double
    , right :: Double
    , up :: Double
    , down :: Double
    }
    deriving stock (Eq, Show)

-- | A view of the map, north up.
data Fit = Fit
    { center :: Place
    , zoom :: Double
    -- ^ In MapLibre's zoom levels.
    }
    deriving stock (Eq, Show)

-- | The world's width at MapLibre's zoom 0, in logical pixels, doubling with each level.
tile :: Double
tile = 512

-- | The sides of the marks' reach, in logical pixels from the world's top left.
data Extent = Extent
    { left :: Double
    , top :: Double
    , right :: Double
    , bottom :: Double
    }

-- | The view that shows the marks whole in a window, as large as they fit: the marks' extent centered in the
-- window.
fitMarks
    :: NonEmpty Mark
    -> Double
    -- ^ The window's width, in logical pixels.
    -> Double
    -- ^ The window's height, in logical pixels.
    -> Double
    -- ^ The most zoom.
    -> Fit
fitMarks marks width height maxZoom =
    Fit
        { center =
            Place
                { lat = latitude ((e.top + e.bottom) / 2 / world)
                , lon = (e.left + e.right) / 2 / world * 360 - 180
                }
        , zoom
        }
  where
    -- Each mark with its place on the unit Web Mercator square.
    unit = fmap (\mark -> (mark, (mark.at.lon + 180) / 360, mercatorY mark.at.lat)) marks
    extent size =
        Extent
            { left = minimum (fmap (\(mark, x, _) -> x * size - mark.left) unit)
            , top = minimum (fmap (\(mark, _, y) -> y * size - mark.up) unit)
            , right = maximum (fmap (\(mark, x, _) -> x * size + mark.right) unit)
            , bottom = maximum (fmap (\(mark, _, y) -> y * size + mark.down) unit)
            }
    worldAt level = tile * 2 ** level
    fits level =
        let at = extent (worldAt level)
         in at.right - at.left <= width && at.bottom - at.top <= height
    halve (lo, hi) =
        let mid = (lo + hi) / 2
         in if fits mid then (mid, hi) else (lo, mid)
    zoom
        | fits maxZoom = maxZoom
        | otherwise = fst (iterate halve (0, maxZoom) !! 30)
    world = worldAt zoom
    e = extent world

-- | A latitude's height on the unit Web Mercator square, 0 at the top.
mercatorY :: Double -> Double
mercatorY lat =
    (1 - log (tan phi + 1 / cos phi) / pi) / 2
  where
    phi = lat * pi / 180

-- | The latitude at a height on the unit Web Mercator square.
latitude :: Double -> Double
latitude y =
    atan ((exp n - exp (negate n)) / 2) * 180 / pi
  where
    n = pi * (1 - 2 * y)
