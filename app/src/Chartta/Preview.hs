-- | A camera that shows all of some marks in a window of the map.
module Chartta.Preview (fitted) where

import Chartta.Camera
    ( Camera (..)
    , Place
    , Point (..)
    , Size (..)
    , World (..)
    , placeAt
    , placeOf
    , within
    , worldOf
    , worldWidth
    )
import Chartta.Drawing (Rect (..))

-- | North up, on a map of this size, for this window of it: as close as the
-- marks allow, but no closer than zoom 16, and with their extent in the
-- window's middle. Each mark reaches so far around its place, in dp. Nothing
-- without marks.
fitted :: Size -> Rect -> [(Place, Rect)] -> Maybe Camera
fitted size window marks
    | null marks = Nothing
    | otherwise = Just (within size camera{center = placeAt size camera shifted})
    where
        camera =
            Camera{center = placeOf (World ((left + right) / 2 / wide) ((top + bottom) / 2 / wide)), zoom, bearing = 0}
        wide = worldWidth zoom
        Rect{left, top, right, bottom} = extent zoom
        -- What is there goes to the display's middle, and so its middle to the
        -- window's.
        shifted =
            Point
                { x = size.width - (window.left + window.right) / 2
                , y = size.height - (window.top + window.bottom) / 2
                }
        zoom = if fits closest then closest else widest 30 0 closest
        closest = 16
        fits at =
            let it = extent at
             in it.right - it.left <= window.right - window.left && it.bottom - it.top <= window.bottom - window.top
        -- The closest that fits, between one that does and one that doesn't.
        widest :: Int -> Double -> Double -> Double
        widest 0 low _ = low
        widest steps low high = if fits middle then widest (steps - 1) middle high else widest (steps - 1) low middle
            where
                middle = (low + high) / 2
        extent at =
            Rect
                { left = minimum [x * worldWidth at + it.left | (World x _, it) <- placed]
                , top = minimum [y * worldWidth at + it.top | (World _ y, it) <- placed]
                , right = maximum [x * worldWidth at + it.right | (World x _, it) <- placed]
                , bottom = maximum [y * worldWidth at + it.bottom | (World _ y, it) <- placed]
                }
        placed = [(worldOf place, it) | (place, it) <- marks]
