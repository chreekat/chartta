-- | How the chrome and the map look: hue, brightness and grid.
module Chartta.Look
    ( Color (..)
    , black
    , white
    , ownshipBlue
    , faded
    , initialHue
    , adjustHue
    , chromeInk
    , minBrightness
    , initialBrightness
    , adjustBrightness
    , gridSquare
    , gridStatus
    )
where

import Data.Bits (shiftL, (.&.), (.|.))
import Data.Fixed (mod')
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Word (Word32)
import Numeric (showFFloat)

import Chartta.Camera (Size (..))

-- | 0xAARRGGBB.
newtype Color = Color Word32
    deriving (Eq, Show)

black, white :: Color
black = Color 0xff000000
white = Color 0xffffffff

-- | The TSD's, sampled from the DCS AH-64D's display: the one color of the
-- chrome that HUE leaves alone.
ownshipBlue :: Color
ownshipBlue = Color 0xff2cf0ec

-- | An opaque color at this opacity.
faded :: Double -> Color -> Color
faded opacity (Color argb) = Color (round (opacity * 255) `shiftL` 24 .|. argb .&. 0xffffff)

-- | In degrees: that of the AH-64D MPD's symbology green (DESIGN.md, Visual).
initialHue :: Double
initialHue = 120

-- | Turned by this fraction of the whole wheel, wrapping around.
adjustHue :: Double -> Double -> Double
adjustHue fraction hue = (hue + fraction * 360) `mod'` 360

-- | The MPD's green, #33FF33, turned to a hue.
chromeInk :: Double -> Color
chromeInk hue = Color (0xff000000 .|. channel 0 `shiftL` 16 .|. channel 240 `shiftL` 8 .|. channel 120)
    where
        -- All of a channel within 60 degrees of its own hue, the least beyond 120.
        channel turn = round (0x33 + 0xcc * max 0 (min 1 (2 - abs (((hue + turn + 180) `mod'` 360) - 180) / 60)))

-- | The dimmest the map may be drawn, as the brightness of its white.
minBrightness :: Double
minBrightness = 0.2

initialBrightness :: Double
initialBrightness = 0.7

-- | Changed by this fraction of the range, and kept within it.
adjustBrightness :: Double -> Double -> Double
adjustBrightness fraction brightness = max minBrightness (min 1 (brightness + fraction * (1 - minBrightness)))

-- | The side of a square of the display's grid: three across its narrow side.
gridSquare :: Size -> Double
gridSquare size = min size.width size.height / 3

-- | A square's side of these kilometers, as the TSD writes it.
gridStatus :: Double -> Text
gridStatus km
    | km >= 10 = rounded km <> "KM"
    | km >= 1 = tenths km <> "KM"
    | km >= 0.01 = rounded (km * 100) <> "0M"
    | otherwise = tenths (km * 1000) <> "M"
    where
        tenths value = Text.pack (showFFloat (Just 1) value "")
        rounded value = Text.pack (show (round value :: Int))
