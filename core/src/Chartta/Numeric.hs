-- | Rounding and number formatting, the way the display writes numbers.
module Chartta.Numeric
    ( roundHalfAway
    , fixed
    , padLeft
    ) where

import Data.Text (Text)
import Data.Text qualified as Text

-- | The nearest integer, a tie going away from zero.
roundHalfAway :: Double -> Int
roundHalfAway x = fromInteger (roundRational (toRational x))

roundRational :: Rational -> Integer
roundRational r
    | r < 0 = negate (roundRational (negate r))
    | otherwise = floor (r + 1 / 2)

-- | A number written with exactly the given count of decimals, rounded from its exact value, a tie going away
-- from zero.
fixed
    :: Int
    -- ^ The count of decimals.
    -> Double
    -> Text
fixed decimals x =
    sign <> Text.pack (show whole) <> fraction
  where
    scaled = roundRational (abs (toRational x) * 10 ^ decimals)
    (whole, part) = scaled `divMod` (10 ^ decimals)
    sign = if x < 0 && scaled /= 0 then "-" else ""
    fraction
        | decimals <= 0 = ""
        | otherwise = "." <> padLeft decimals '0' (Text.pack (show part))

-- | Text padded on the left to at least the given width.
padLeft :: Int -> Char -> Text -> Text
padLeft = Text.justifyRight
