-- | The display grid: square, fixed to the screen, an intersection at its center.
module Chartta.Ui.Grid
    ( gridSquare
    , gridStatus
    ) where

import Chartta.Numeric (fixed, roundHalfAway)
import Data.Text (Text)
import Data.Text qualified as Text

-- | The side of a grid square on a display: three squares across its narrow side.
gridSquare
    :: Double
    -- ^ The display's width.
    -> Double
    -- ^ The display's height.
    -> Double
gridSquare width height = min width height / 3

-- | The grid status: a square's side in kilometers, as the TSD writes it.
gridStatus :: Double -> Text
gridStatus km
    | km >= 10 = Text.pack (show (roundHalfAway km)) <> "KM"
    | km >= 1 = fixed 1 km <> "KM"
    | otherwise = Text.pack (show (roundHalfAway (km * 100) * 10)) <> "M"
