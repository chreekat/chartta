{-# LANGUAGE StrictData #-}

-- | The phone's position as it is followed. Times are in seconds since the
-- phone started, its sleep included.
module Chartta.Tracking
    ( Tracking (..)
    , Fix (..)
    , Trouble (..)
    , Report (..)
    , Freshness (..)
    , untracked
    , track
    , freshness
    , lost
    , positionLines
    )
where

import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)

import Chartta.Camera (Place)
import Chartta.Geo (latLonText)

data Fix = Fix
    { place :: Place
    , accuracy :: Maybe Double
      -- ^ The radius, in meters, that the phone is likely within.
    , at :: Double
    }
    deriving (Eq, Show)

-- | Why the position can't be read.
data Trouble
    = -- | Location is off.
      Off
    | -- | The app may not read it.
      Refused
    deriving (Eq, Ord, Show, Enum, Bounded)

-- | What the phone says of its position.
data Report
    = -- | Fixes may come from this time on.
      Following Double
    | Fixed Fix
    | Unavailable Trouble
    deriving (Eq, Show)

data Tracking = Tracking
    { fix :: Maybe Fix
      -- ^ The last there was.
    , since :: Maybe Double
      -- ^ When following last began.
    , trouble :: Maybe Trouble
    }
    deriving (Eq, Show)

-- | A position that is stale is where the phone was, not where it is.
data Freshness = Live | Stale
    deriving (Eq, Show, Enum, Bounded)

untracked :: Tracking
untracked = Tracking{fix = Nothing, since = Nothing, trouble = Nothing}

track :: Report -> Tracking -> Tracking
track report tracking = case report of
    Following now -> tracking{since = Just now, trouble = Nothing}
    Fixed fix -> tracking{fix = Just fix, trouble = Nothing}
    Unavailable trouble -> tracking{trouble = Just trouble}

-- | Whether fixes should be coming but have not for so long that something
-- must keep them from it. One comes each second, but a receiver that has been
-- off for days needs most of a minute under open sky.
lost :: Double -> Tracking -> Bool
lost now tracking = tracking.trouble == Nothing && maybe False (long now) latest
    where
        latest = max ((.at) <$> tracking.fix) tracking.since

-- | Whether this was too long ago for a fix that is followed by others.
long :: Double -> Double -> Bool
long now at = now - at > 70

-- | By the fix's own age: following anew doesn't make an old one current.
freshness :: Double -> Tracking -> Freshness
freshness now tracking
    | tracking.trouble /= Nothing || maybe True (long now . (.at)) tracking.fix = Stale
    | otherwise = Live

-- | The two lines of the present position's window, in the TSD's columns,
-- those for what isn't known left blank: the fix's accuracy, or how old it is
-- once that says more; and the place.
positionLines :: Double -> Tracking -> Maybe [Text]
positionLines now tracking = said <$> tracking.fix
    where
        said fix = [Text.justifyRight columns ' ' (about fix), Text.justifyLeft columns ' ' (latLonText fix.place)]
        columns = 31
        about fix = case (freshness now tracking, fix.accuracy) of
            (Live, meters) -> maybe "" accuracyText meters
            (Stale, _) -> "LAST " <> ageText (now - fix.at)

accuracyText :: Double -> Text
accuracyText meters
    | meters < 999.5 = "±" <> number meters <> "M"
    | otherwise = "±" <> Text.pack (showFFloat (Just 1) (meters / 1000) "") <> "KM"

-- | In its largest whole unit.
ageText :: Double -> Text
ageText age
    | age >= 3600 = whole (age / 3600) <> " H"
    | age >= 60 = whole (age / 60) <> " MIN"
    | otherwise = whole age <> " S"
    where
        whole value = Text.pack (show (max 0 (floor value) :: Int))

number :: Double -> Text
number value = Text.pack (show (round value :: Int))
