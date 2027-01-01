-- | The symbols that the map has at places on it, drawn as the chrome is.
module Chartta.Symbols (Symbol (..), symbols, ownposName) where

import Data.Text (Text)

import Chartta.Camera (Point (..), Size (..))
import Chartta.Drawing (Rect (..), Shape (..), Stroke (..))
import Chartta.Look (Color, black, ownshipBlue)
import Chartta.Tracking (Freshness (..))

data Symbol = Symbol
    { name :: Text
      -- ^ What the map's style asks for it by.
    , size :: Size
    , shapes :: [Shape]
    }
    deriving (Eq, Show)

-- | Those that stay as they are.
symbols :: [Symbol]
symbols = ownpos <$> [minBound ..]

ownposName :: Freshness -> Text
ownposName = \case Live -> "ownpos"; Stale -> "ownpos-stale"

-- | The phone's position: a bold ring with a dot at its exact center and
-- small antlers on top. It is hollow when stale.
ownpos :: Freshness -> Symbol
ownpos freshness =
    Symbol
        { name = ownposName freshness
        , size = Size{width = 2 * center, height = 2 * center}
        , shapes =
            [circle 9 (if freshness == Live then Just black else Nothing) (Just (Stroke ownshipBlue 3))]
                <> [circle 1.75 (Just ownshipBlue) Nothing]
                <> concat [rounded (mirrored side <$> part) | side <- [-1, 1], part <- [beam, forward, out]]
        }
    where
        -- Room for the antlers.
        center = 18
        -- The right antler, from the ring up and out, and its two tines.
        beam = [curve (n / 8) | n <- [0 .. 8]]
        curve t = (bend 3 7 6 t, bend (-5.2) (-9) (-14) t)
        bend from by to t = (1 - t) * (1 - t) * from + 2 * t * (1 - t) * by + t * t * to
        forward = [(6.3, -10.5), (3.5, -13)]
        out = [(6.8, -8.5), (10.5, -10.5)]
        mirrored side (x, y) = Point{x = center + side * x, y = center + y - 1.5}
        -- With round ends and bends.
        rounded points =
            Lines points (Stroke ownshipBlue 3)
                : [dot at | at <- points]
        dot at = circleAt at 1.5 (Just ownshipBlue) Nothing
        circle = circleAt Point{x = center, y = center}
        circleAt :: Point -> Double -> Maybe Color -> Maybe Stroke -> Shape
        circleAt at radius =
            Box Rect{left = at.x - radius, top = at.y - radius, right = at.x + radius, bottom = at.y + radius} radius
