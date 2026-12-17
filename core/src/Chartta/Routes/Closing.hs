-- | How fast navigation's destination draws near, and when it is reached at that pace.
module Chartta.Routes.Closing
    ( Closing (..)
    , initialClosing
    , closingWindow
    , closingSpan
    , minClosingKmh
    , maxEte
    , closingAfter
    , closingSpeed
    , ete
    , eteText
    ) where

import Chartta.Numeric (padLeft, roundHalfAway)
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (NominalDiffTime, UTCTime, addUTCTime, diffUTCTime)

-- | The phone's straight-line distances to the destination, kept for 'closingWindow'.
data Closing = Closing
    { destination :: Maybe Int
    -- ^ The waypoint the distances are to; 'Nothing' without one.
    , samples :: [(UTCTime, Double)]
    -- ^ The distances, in kilometers, at the times of the fixes they were taken from, oldest first.
    , carried :: Maybe Double
    -- ^ The closing speed to the previous destination, in km/h, if it had one.
    }
    deriving stock (Eq, Show)

-- | No distances, to no destination.
initialClosing :: Closing
initialClosing = Closing{destination = Nothing, samples = [], carried = Nothing}

-- | How far back distances count toward the closing speed.
closingWindow :: NominalDiffTime
closingWindow = 5 * 60

-- | How long the distances must span to give a closing speed.
closingSpan :: NominalDiffTime
closingSpan = 15

-- | The closing speed below which there is no ETE, in km/h: about a tenth of walking pace.
minClosingKmh :: Double
minClosingKmh = 0.5

-- | The longest ETE shown, as on the TSD.
maxEte :: NominalDiffTime
maxEte = 10 * 3600

-- | The distances with one more, those past 'closingWindow' dropped; a new destination starts the distances over,
-- carrying the closing speed so far. A fix out of order adds nothing.
closingAfter
    :: Closing
    -> Maybe Int
    -- ^ The destination now.
    -> UTCTime
    -- ^ The time of the fix.
    -> Double
    -- ^ The distance to the destination at the fix, in kilometers.
    -> Closing
closingAfter closing destination at km
    | destination /= closing.destination =
        Closing
            { destination
            , samples = [(at, km) | Just _ <- [destination]]
            , carried = closingSpeed closing
            }
    | Nothing <- destination = closing
    | any ((at <=) . fst) (lastOf closing.samples) = closing
    | otherwise = closing{samples = filter ((>= from) . fst) closing.samples <> [(at, km)]}
  where
    from = addUTCTime (negate closingWindow) at
    lastOf = take 1 . reverse

-- | How fast the distance shrinks, in km/h: the slope of the line through the distances over time, so the jitter
-- of single fixes averages out, and a winding trail slows it as it should; until they span 'closingSpan', the
-- speed carried from the previous destination, if any.
closingSpeed :: Closing -> Maybe Double
closingSpeed closing = case NonEmpty.nonEmpty closing.samples of
    Just samples@((t0, _) :| _)
        | diffUTCTime (fst (NonEmpty.last samples)) t0 >= closingSpan -> Just (slope t0 closing.samples)
    _ -> closing.carried
  where
    slope t0 samples =
        negate covariance / variance
      where
        hoursOf :: UTCTime -> Double
        hoursOf t = fromRational (toRational (diffUTCTime t t0) / 3600)
        n = fromIntegral (length samples)
        meanT = sum [hoursOf t | (t, _) <- samples] / n
        meanD = sum (map snd samples) / n
        covariance = sum [(hoursOf t - meanT) * (km - meanD) | (t, km) <- samples]
        variance = sum [(hoursOf t - meanT) ^ (2 :: Int) | (t, _) <- samples]

-- | The time to cover a distance at a closing speed; 'Nothing' below 'minClosingKmh' or past 'maxEte'.
ete
    :: Double
    -- ^ The distance, in kilometers.
    -> Maybe Double
    -- ^ The closing speed, in km/h, if there is one.
    -> Maybe NominalDiffTime
ete km closingKmh = do
    kmh <- closingKmh
    let time = fromIntegral (roundHalfAway (km / kmh * 3600))
    if kmh < minClosingKmh || time > maxEte then Nothing else Just time

-- | An ETE as the TSD shows it: HH:MM from five minutes on, M:SS under.
eteText :: NominalDiffTime -> Text
eteText time
    | time >= 5 * 60 = two (minutes `quot` 60) <> ":" <> two (minutes `mod` 60)
    | otherwise = digits minutes <> ":" <> two (seconds `mod` 60)
  where
    seconds = truncate time :: Int
    minutes = seconds `quot` 60
    digits = Text.pack . show
    two = padLeft 2 '0' . digits
