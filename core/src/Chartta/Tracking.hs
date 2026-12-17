-- | Following the phone's position: what the location source says, and where that leaves the last fix.
module Chartta.Tracking
    ( LocationTrouble (..)
    , LocationEvent (..)
    , Fix (..)
    , FixCheck (..)
    , Freshness (..)
    , fixOverdue
    , Tracking (..)
    , initialTracking
    , track
    , checkDue
    , checking
    , checked
    , freshness
    ) where

import Chartta.Geo (Place)
import Data.Time (NominalDiffTime, UTCTime, diffUTCTime)

-- | Why the phone's position cannot be read.
data LocationTrouble
    = -- | Location is off.
      Off
    | -- | The app may not read it.
      Refused
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | What the phone's location source has to say.
data LocationEvent
    = -- | Tracking (re)began: fixes may follow.
      TrackingStarted
    | -- | A fix.
      FixEvent Fix
    | -- | The position cannot be read.
      Unavailable LocationTrouble
    deriving stock (Eq, Show)

-- | A reading of the phone's position.
data Fix = Fix
    { place :: Place
    , accuracyM :: Double
    -- ^ The radius, in meters, the true position is likely within.
    , at :: UTCTime
    -- ^ When the fix was taken, which may be before it arrived.
    }
    deriving stock (Eq, Show)

-- | Where a check for a fix stands: asking the phone for one outright, once the regular fixes stop, before calling
-- the fix lost.
data FixCheck
    = -- | No check: fixes are coming.
      Idle
    | -- | Asking for a fix.
      Checking
    | -- | The check found none: the fix is lost.
      Failed
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | Whether the phone's position is current.
data Freshness = Live | Stale
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | How long without a fix before checking for one: the fix interval, and some slack.
fixOverdue :: NominalDiffTime
fixOverdue = 10

-- | The phone's position as tracked: the last fix, and what stands between it and the next.
data Tracking = Tracking
    { here :: Maybe Place
    -- ^ The last fix's position.
    , accuracyM :: Maybe Double
    -- ^ The last fix's accuracy, in meters.
    , lastFix :: Maybe UTCTime
    -- ^ When the last fix came.
    , since :: Maybe UTCTime
    -- ^ When tracking last began.
    , trouble :: Maybe LocationTrouble
    -- ^ Why the position cannot be read, if it cannot.
    , check :: FixCheck
    }
    deriving stock (Eq, Show)

-- | Tracking before anything is known: no fix, no trouble, no check.
initialTracking :: Tracking
initialTracking =
    Tracking
        { here = Nothing
        , accuracyM = Nothing
        , lastFix = Nothing
        , since = Nothing
        , trouble = Nothing
        , check = Idle
        }

-- | Tracking after an event. Any event ends a check under way: a fix or trouble settles it, and tracking starting
-- anew begins the wait for a fix afresh.
track
    :: Tracking
    -> LocationEvent
    -> UTCTime
    -- ^ Now.
    -> Tracking
track tracking event now = case event of
    TrackingStarted -> tracking{since = Just now, trouble = Nothing, check = Idle}
    FixEvent fix ->
        Tracking
            { here = Just fix.place
            , accuracyM = Just fix.accuracyM
            , lastFix = Just now
            , since = tracking.since
            , trouble = Nothing
            , check = Idle
            }
    Unavailable trouble -> tracking{trouble = Just trouble, check = Idle}

-- | Whether a check for a fix is due: tracking, with no fix for 'fixOverdue' since the last one or since tracking
-- began, whichever was later, and no check under way or failed.
checkDue
    :: Tracking
    -> UTCTime
    -- ^ Now.
    -> Bool
checkDue tracking now = case (tracking.trouble, tracking.check, latest tracking) of
    (Nothing, Idle, Just from) -> now `diffUTCTime` from > fixOverdue
    _ -> False

-- | The later of the last fix and tracking's beginning.
latest :: Tracking -> Maybe UTCTime
latest tracking = max tracking.lastFix tracking.since

-- | Tracking with a check for a fix under way.
checking :: Tracking -> Tracking
checking tracking = tracking{check = Checking}

-- | Tracking once the check for a fix ends: with its fix, or, without one, the fix lost. A check no longer under
-- way, settled by an event meanwhile, changes nothing.
checked
    :: Tracking
    -> Maybe Fix
    -- ^ The fix the check found, if any.
    -> UTCTime
    -- ^ Now.
    -> Tracking
checked tracking found now = case (tracking.check, found) of
    (Checking, Just fix) -> track tracking (FixEvent fix) now
    (Checking, Nothing) -> tracking{check = Failed}
    _ -> tracking

-- | Whether the position is current: not while trouble keeps it from being read, nor once a check for a fix
-- failed.
freshness :: Tracking -> Freshness
freshness tracking = case (tracking.trouble, tracking.check) of
    (Nothing, Idle) -> Live
    (Nothing, Checking) -> Live
    _ -> Stale
