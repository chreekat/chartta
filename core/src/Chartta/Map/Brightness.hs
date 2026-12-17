-- | How bright the map is drawn.
module Chartta.Map.Brightness
    ( minBrightness
    , initialBrightness
    , adjustBrightness
    ) where

-- | The dimmest the map may be drawn, as the brightness of its white.
minBrightness :: Double
minBrightness = 0.2

-- | The brightness the map is first drawn at.
initialBrightness :: Double
initialBrightness = 0.7

-- | A brightness changed by a fraction of the range from 'minBrightness' to full, and kept within it.
adjustBrightness
    :: Double
    -- ^ The brightness.
    -> Double
    -- ^ The fraction of the range to change it by.
    -> Double
adjustBrightness brightness fraction = max minBrightness (min 1 (brightness + fraction * (1 - minBrightness)))
