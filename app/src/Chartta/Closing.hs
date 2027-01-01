{-# LANGUAGE StrictData #-}

-- | How fast navigation's destination comes closer, and when the phone is there
-- at that pace. Distances are in kilometers, straight; times in seconds.
module Chartta.Closing (Closing (..), notClosing, closer, closingSpeed, timeLeft, Ahead (..)) where

import Data.Text (Text)

import Chartta.Camera (Place)

data Closing = Closing
    { toward :: Maybe Place
    , samples :: [Sample]
      -- ^ The last first, over 'window'.
    , carried :: Maybe Double
      -- ^ The speed toward the destination before this one.
    }
    deriving (Eq, Show)

-- | How far it was at a time.
data Sample = Sample{at, km :: Double}
    deriving (Eq, Show)

notClosing :: Closing
notClosing = Closing{toward = Nothing, samples = [], carried = Nothing}

-- | How far back distances count.
window :: Double
window = 300

-- | With the distance to a place at a time. Another place starts the distances
-- over.
closer :: Place -> Double -> Double -> Closing -> Closing
closer place at km closing
    | closing.toward /= Just place = Closing{toward = Just place, samples = [now], carried = closingSpeed closing}
    | (last' : _) <- closing.samples, at <= last'.at = closing
    -- All of them, for no work to pile up while nobody asks for the speed.
    | otherwise = length kept `seq` closing{samples = now : kept}
    where
        now = Sample{at, km}
        kept = takeWhile (\it -> at - it.at <= window) closing.samples

-- | In km/h: by the slope of the line through the distances, so that the jitter
-- of single positions evens out. Until they are over 15 s it is that toward the
-- last destination.
closingSpeed :: Closing -> Maybe Double
closingSpeed closing = case closing.samples of
    latest : _
        | first <- last closing.samples
        , latest.at - first.at >= 15 ->
            let hours it = (it.at - first.at) / 3600
                mean of' = sum (of' <$> closing.samples) / fromIntegral (length closing.samples)
                (meanAt, meanKm) = (mean hours, mean (.km))
                off it = hours it - meanAt
             in Just
                    ( -( sum [off it * (it.km - meanKm) | it <- closing.samples]
                            / sum [off it ** 2 | it <- closing.samples]
                       )
                    )
    _ -> closing.carried

-- | How long this far takes at a closing speed: nothing when that is hardly any,
-- or for more than ten hours, as on the TSD.
timeLeft :: Double -> Double -> Maybe Double
timeLeft km speed
    | speed < 0.5 || seconds > 36000 = Nothing
    | otherwise = Just seconds
    where
        seconds = fromIntegral (round (km / speed * 3600) :: Int)

-- | What the display says of navigation's destination.
data Ahead = Ahead
    { name :: Text
    , distance :: Maybe Double
    , speed :: Maybe Double
    , time :: Maybe Double
    }
    deriving (Eq, Show)
