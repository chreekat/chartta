-- | What is drawn over the map, as data. Lengths are in dp.
module Chartta.Drawing
    ( Shape (..)
    , Rect (..)
    , Stroke (..)
    , letterSize
    , letterWidth
    , lineHeight
    , lineAscent
    , encode
    )
where

import Data.Text (Text)

import Chartta.Camera (Point (..))
import Chartta.Look (Color (..))

data Rect = Rect{left, top, right, bottom :: Double}
    deriving (Eq, Show)

data Stroke = Stroke Color Double
    deriving (Eq, Show)

-- | Later ones go over earlier ones.
data Shape
    = -- | A line of text in chartta's typeface: its size, its ink, and what
      -- is behind it, as large as the line. The point is the line's top left.
      Words Point Double Color (Maybe Color) Text
    | -- | With corners of this radius. The outline is all inside.
      Box Rect Double (Maybe Color) (Maybe Stroke)
    | -- | From point to point, the outline half on each side.
      Lines [Point] Stroke
    | -- | All that is inside of a closed line.
      Area [Point] Color
    | -- | Of the shapes, only what is inside.
      Inside Rect [Shape]
    deriving (Eq, Show)

-- | The size of a label's text.
letterSize :: Double
letterSize = 14

-- | How wide a character of this size is, in chartta's typeface. The flake
-- checks this and the next two.
letterWidth :: Double -> Double
letterWidth = (* 0.6)

-- | How high a line of this size is.
lineHeight :: Double -> Double
lineHeight = (* 0.95)

-- | How far a line's baseline is below its top.
lineAscent :: Double -> Double
lineAscent = (* 0.832)

-- | The numbers and texts that Overlay.java draws from. Each shape is a
-- number for its kind and then what that kind has.
encode :: [Shape] -> ([Double], [Text])
encode shapes = (concatMap fst parts, concatMap snd parts)
    where
        parts = shape <$> shapes
        shape = \case
            Words at size ink paper text ->
                ( [0, at.x, at.y + lineAscent size, size, color ink, maybe 0 color paper, at.y, at.y + lineHeight size]
                , [text]
                )
            Box rect radius fill stroke ->
                let Stroke ink width = maybe (Stroke (Color 0) 0) id stroke
                 in ([1] <> corners rect <> [radius, maybe 0 color fill, color ink, width], [])
            Lines points (Stroke ink width) ->
                ( [2, color ink, width, fromIntegral (length points)] <> concat [[point.x, point.y] | point <- points]
                , []
                )
            Area points ink ->
                ([5, color ink, fromIntegral (length points)] <> concat [[point.x, point.y] | point <- points], [])
            Inside rect inside ->
                let (numbers, texts) = encode inside
                 in ([3] <> corners rect <> numbers <> [4], texts)
        corners rect = [rect.left, rect.top, rect.right, rect.bottom]
        -- 0, which is transparent, stands for none.
        color (Color argb) = fromIntegral argb
