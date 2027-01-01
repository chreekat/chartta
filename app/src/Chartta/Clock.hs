-- | The time of day and the date.
module Chartta.Clock (Clock (..), decimalYear, clockText) where

import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Calendar (fromGregorian, toGregorian)
import Data.Time.Clock (UTCTime (..), diffUTCTime)
import Data.Time.Clock.POSIX (posixSecondsToUTCTime)

data Clock = Clock
    { time :: Double
      -- ^ In seconds since 1970.
    , ahead :: Double
      -- ^ How far local time is ahead of UTC, in seconds.
    }
    deriving (Eq, Show)

-- | The date as a year and how much of it has gone.
decimalYear :: Clock -> Double
decimalYear clock =
    fromIntegral year
        + realToFrac (now `diffUTCTime` start year) / realToFrac (start (year + 1) `diffUTCTime` start year)
    where
        now = posixSecondsToUTCTime (realToFrac clock.time)
        (year, _, _) = toGregorian now.utctDay
        start of' = UTCTime (fromGregorian of' 1 1) 0

-- | The local time this many seconds from now, HH:MM.
clockText :: Clock -> Double -> Text
clockText clock later = two (minutes `div` 60 `mod` 24) <> ":" <> two (minutes `mod` 60)
    where
        minutes = floor ((clock.time + clock.ahead + later) / 60) :: Int
        two = Text.justifyRight 2 '0' . Text.pack . show
