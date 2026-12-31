-- | Pinches a map that is only its center and zoom, as moves.c does, and says
-- how far off it ends: runghc -ihaskell test/PinchTest.hs
module Main (main) where

import Control.Monad (unless)
import Data.List (foldl')
import System.Exit (exitFailure)

import Pinch

density, width, height :: Double
density = 2.625
width = 1080
height = 2272

-- | The map's center, in pixels of the whole world at zoom 0, and its zoom.
data Camera = Camera Double Double Double

trueCenter :: (Double, Double)
trueCenter = (density * 412 / 2, density * 866 / 2)

-- | The place under a point of the view, and where a place is in the view.
under :: Camera -> (Double, Double) -> (Double, Double)
under (Camera x y zoom) (px, py) = (x + (px - fst trueCenter) / 2 ** zoom, y + (py - snd trueCenter) / 2 ** zoom)

at :: Camera -> (Double, Double) -> (Double, Double)
at (Camera x y zoom) (wx, wy) = ((wx - x) * 2 ** zoom + fst trueCenter, (wy - y) * 2 ** zoom + snd trueCenter)

step :: (Double, Double) -> Camera -> (Hold, Hold) -> Camera
step center camera@(Camera _ _ zoom) (from, now) =
    let (point, scale) = move center from now
        (x, y) = under camera point
     in Camera x y (zoom + logBase 2 scale)

-- | The fingers' places, evenly from one pair to the other.
fingers :: Double -> Double -> [Hold]
fingers from to = [hold [(540 - d, 720), (540 + d, 720)] | i <- [0 .. 90 :: Int], let d = 1080 * (from + (to - from) * fromIntegral i / 90)]

main :: IO ()
main = do
    let start = Camera 100 100 10
        pinch center camera places = foldl' (step center) camera (zip places (drop 1 places))
        closer center camera = pinch center camera (fingers 0.1 0.4)
        back center camera = pinch center camera (fingers 0.4 0.1)
        five center = iterate (back center . closer center) start !! 4
        mark = under start (700, 720)
        shown center = (fst (at (closer center (five center)) mark), fst (at (back center (closer center (five center))) mark))
        ours = (centerOf density width, centerOf density height)
    putStrLn ("place at x 700, in the fifth pinch and after it, as it should be: " <> show (540 + 4 * (700 - 540) :: Double, 700 :: Double))
    putStrLn ("with the center half the view's width, as before: " <> show (shown (width / 2, height / 2)))
    putStrLn ("now: " <> show (shown ours))
    -- A drag moves what is under the finger by as much as the finger.
    let dragged = pinch ours start [hold [(540, 1100 - 8 * i)] | i <- [0 .. 90]]
        (_, y) = at dragged (under start (540, 1100))
    putStrLn ("a place dragged from y 1100 to 380: " <> show y)
    let (zoomed, after) = shown ours
    unless (abs (zoomed - 1180) < 1 && abs (after - 700) < 1 && abs (y - 380) < 1) exitFailure
