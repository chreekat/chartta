-- | The hue the chrome is drawn in.
module Chartta.Ui.Hue
    ( Ink (..)
    , mpdGreen
    , initialHue
    , adjustHue
    , chromeInk
    ) where

import Chartta.Numeric (roundHalfAway)
import Data.Fixed (mod')
import Data.Word (Word8)

-- | An opaque color, as sRGB.
data Ink = Ink
    { red :: Word8
    , green :: Word8
    , blue :: Word8
    }
    deriving stock (Eq, Ord, Show)

-- | The AH-64D's MPD symbology green (DESIGN.md, Visual).
mpdGreen :: Ink
mpdGreen = Ink{red = 0x33, green = 0xFF, blue = 0x33}

-- | The chrome's first hue, in degrees: 'mpdGreen''s.
initialHue :: Double
initialHue = 120

-- | A hue turned by a fraction of the whole wheel, wrapping around.
adjustHue
    :: Double
    -- ^ The hue, in degrees.
    -> Double
    -- ^ The fraction of the wheel to turn it by.
    -> Double
adjustHue hue fraction = (hue + fraction * 360) `mod'` 360

-- | The chrome's ink at a hue, in degrees from 0 up to 360: 'mpdGreen' turned to it, its saturation and lightness
-- kept.
chromeInk :: Double -> Ink
chromeInk hue =
    Ink{red = channel r, green = channel g, blue = channel b}
  where
    (saturation, lightness) = saturationLightness mpdGreen
    chroma = (1 - abs (2 * lightness - 1)) * saturation
    secondary = chroma * (1 - abs ((hue / 60) `mod'` 2 - 1))
    match = lightness - chroma / 2
    (r, g, b)
        | hue < 60 = (chroma, secondary, 0)
        | hue < 120 = (secondary, chroma, 0)
        | hue < 180 = (0, chroma, secondary)
        | hue < 240 = (0, secondary, chroma)
        | hue < 300 = (secondary, 0, chroma)
        | otherwise = (chroma, 0, secondary)
    channel part = fromIntegral (roundHalfAway ((part + match) * 0xFF))

-- | An ink's saturation and lightness in the HSL model, each from 0 to 1.
saturationLightness :: Ink -> (Double, Double)
saturationLightness ink =
    (saturation, lightness)
  where
    parts = [fromIntegral part / 0xFF | part <- [ink.red, ink.green, ink.blue]]
    most = maximum parts
    least = minimum parts
    lightness = (most + least) / 2
    saturation
        | least == most = 0
        | otherwise = max 0 (min 1 ((most - least) / (1 - abs (2 * lightness - 1))))
