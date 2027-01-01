-- | How the user's points are drawn on the map, each with its label at its
-- left, and which one a finger touches.
module Chartta.Marks (Mark (..), marks, markRight, reachOf, pick) where

import Data.List (minimumBy)
import Data.Map.Strict qualified as Map
import Data.Ord (comparing)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text qualified as Text

import Chartta.Camera (Place, Point (..), Size (..))
import Chartta.Drawing (Rect (..), Shape (..), Stroke (..), letterSize, letterWidth, lineHeight)
import Chartta.Look (Color, black)
import Chartta.Points (PointType (..), Points, Waypoint (..), mapText, typeCode)
import Chartta.Symbols (Symbol (..))

data Mark = Mark
    { place :: Place
    , symbol :: Symbol
    }
    deriving (Eq, Show)

-- | In this ink, with the labels of these points highlighted.
marks :: Color -> Set Int -> Points -> [Mark]
marks ink highlighted points =
    [ Mark{place = point.place, symbol = drawn ink (index `Set.member` highlighted) index point}
    | (index, point) <- Map.toList points
    ]

-- | How far a mark reaches around its place, in dp.
reachOf :: Mark -> Rect
reachOf mark =
    Rect
        { left = markRight - symbol.size.width
        , top = -(symbol.size.height / 2)
        , right = markRight
        , bottom = symbol.size.height / 2
        }
    where
        symbol = mark.symbol

-- | How far left of its symbol's right edge a mark's place is.
markRight :: Double
markRight = 10

-- | The side of the square that a point is drawn in. A plain one is about
-- half as large as the phone's position, as on the TSD; a pictogram needs
-- twice that to be read.
sideOf :: PointType -> Double
sideOf = \case
    Plain -> 10
    _ -> 20

-- | How far a point's label reaches from the middle of its symbol.
reach :: Int -> Waypoint -> Double
reach index point =
    sideOf point.kind / 2 + 2 + letterWidth letterSize * fromIntegral (Text.length (mapText index point))

drawn :: Color -> Bool -> Int -> Waypoint -> Symbol
drawn ink highlighted index point =
    Symbol
        { name = Text.intercalate "/" (["point", typeCode point.kind, text] <> ["highlighted" | highlighted])
        , size = Size{width = middle.x + markRight, height = 2 * middle.y}
        , shapes =
            Words Point{x = 0, y = middle.y - lineHeight letterSize / 2} letterSize letters (Just paper) text
                : pictogram ink point.kind middle
        }
    where
        text = mapText index point
        middle = Point{x = reach index point, y = 10}
        (letters, paper) = if highlighted then (black, ink) else (ink, black)

-- | A plain point's bold ring, or a hollow pictogram.
pictogram :: Color -> PointType -> Point -> [Shape]
pictogram ink kind middle = case kind of
    Plain -> [Box (around (0.5, 0.5) 0.5) 5 (Just black) (Just (Stroke ink 3.25))]
    -- The European parking sign: a bold P in a rounded square.
    Parking ->
        [ Box Rect{left = (at (0.05, 0)).x, top = (at (0, 0.05)).y, right = (at (0.95, 0)).x, bottom = (at (0, 0.95)).y} 3.4 (Just black) (Just (Stroke ink 2))
        , Lines
            ( at
                <$> [(0.354, 0.78), (0.354, 0.27), (0.54, 0.27)]
                    <> [(0.54 + 0.1125 * sin turn, 0.3825 - 0.1125 * cos turn) | turn <- arc 0 pi]
                    <> [(0.354, 0.495)]
            )
            (Stroke ink 2)
        ]
    -- An arrow leaving a ring, and one entering it.
    Start -> ring (0.24, 0.5) : arrow 0.45 0.95
    End -> ring (0.76, 0.5) : arrow 0.05 0.55
    -- A cup, its handle at its right.
    Break ->
        rounded [at (0.725 + 0.175 * cos turn, 0.52 + 0.14 * sin turn) | turn <- arc (-1.4) 1.4]
            <> hollow [(0.15, 0.3), (0.7, 0.3), (0.62, 0.82), (0.23, 0.82)]
    -- A tent, its door open at the bottom.
    NightStop ->
        hollow [(0.08, 0.85), (0.5, 0.15), (0.92, 0.85)]
            <> [Area (at <$> [(0.5, 0.48), (0.36, 0.85), (0.64, 0.85)]) ink]
    where
        side = sideOf kind
        -- By how far along the square's sides it is.
        at (x, y) = Point{x = middle.x + (x - 0.5) * side, y = middle.y + (y - 0.5) * side}
        around center radius =
            let Point{x, y} = at center
                far = radius * side
             in Rect{left = x - far, top = y - far, right = x + far, bottom = y + far}
        -- Half of its line is outside of the ring's radius.
        ring center = Box (around center (0.17 + 1 / side)) (0.17 * side + 1) (Just black) (Just (Stroke ink 2))
        arc :: Double -> Double -> [Double]
        arc from to = [from + (to - from) * n / 8 | n <- [0 .. 8]]
        -- The paging arrow's shape, pointing right.
        arrow from to =
            let neck = to - 0.375
                line =
                    at <$> [(from, 0.4), (neck, 0.4), (neck, 0.25), (to, 0.5), (neck, 0.75), (neck, 0.6), (from, 0.6)]
             in [Area line black, Lines (closed line) (Stroke ink 1.5)]
        hollow corners = let line = at <$> corners in Area line black : rounded (closed line)
        -- Over its first corner twice, for that to be as sharp as the others.
        closed line = line <> take 2 line
        -- With round ends and corners.
        rounded line = Lines line (Stroke ink 2) : [dot point | point <- line]
        dot point =
            Box
                Rect{left = point.x - 1, top = point.y - 1, right = point.x + 1, bottom = point.y + 1}
                1
                (Just ink)
                Nothing

-- | The point whose symbol or label a finger touches, given where places are
-- on the display: the nearest if there are several.
pick :: (Place -> Point) -> Points -> Point -> Maybe Int
pick onDisplay points finger =
    case [(far, index) | (index, point) <- Map.toList points, Just far <- [touching index point]] of
        [] -> Nothing
        touched -> Just (snd (minimumBy (comparing fst) touched))
    where
        touching index point
            | far <= sideOf point.kind / 2 + slop || besides = Just far
            | otherwise = Nothing
            where
                at = onDisplay point.place
                far = sqrt ((finger.x - at.x) ** 2 + (finger.y - at.y) ** 2)
                besides =
                    finger.x > at.x - reach index point - slop
                        && finger.x < at.x + slop
                        && abs (finger.y - at.y) < 9 + slop
        -- How far beside it a finger may land.
        slop = 10
