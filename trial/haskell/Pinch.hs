-- | How the map must move for the places under the fingers to stay there.
module Pinch (Hold (..), hold, centerOf, move) where

-- | The middle of the fingers, and how far they are from it, in pixels.
data Hold = Hold
    { count :: Int
    , middleX, middleY, apart :: Double
    }

hold :: [(Double, Double)] -> Hold
hold places = Hold (length places) x y (mean [sqrt ((px - x) * (px - x) + (py - y) * (py - y)) | (px, py) <- places])
  where
    mean values = sum values / fromIntegral (length values)
    x = mean (map fst places)
    y = mean (map snd places)

-- | Where the map has its center, of a view this many pixels wide or high.
-- MapLibre takes the size in whole dp, rounded up; half a pixel's error in
-- each of a pinch's steps takes the map well off its place.
centerOf :: Double -> Double -> Double
centerOf density size = density * fromIntegral (ceiling (size / density) :: Int) / 2

-- | Given the map's center in the view: the point of the view that must come
-- to it, and how much closer the map comes, 1 for not at all.
move :: (Double, Double) -> Hold -> Hold -> ((Double, Double), Double)
move (centerX, centerY) from now =
    ((middleX from + (centerX - middleX now) / scale, middleY from + (centerY - middleY now) / scale), scale)
  where
    scale = if count now > 1 && apart from > 1 && apart now > 1 then apart now / apart from else 1
