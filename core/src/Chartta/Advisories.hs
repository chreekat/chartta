-- | Advisories, as the EUFD shows them.
module Chartta.Advisories
    ( Advisory (..)
    , activeAdvisories
    , shownAdvisories
    , stillCleared
    , advisoryText
    ) where

import Chartta.Tracking (FixCheck (..), LocationTrouble (..), Tracking (..))
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

-- | An advisory: something the user should know that the display does not otherwise show.
data Advisory = LocationOff | LocationRefused | NoFix
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | The advisories in force while tracking: location trouble, if any, or else no fix, once a check for one failed.
activeAdvisories :: Tracking -> Set Advisory
activeAdvisories tracking = case (tracking.trouble, tracking.check) of
    (Just Off, _) -> Set.singleton LocationOff
    (Just Refused, _) -> Set.singleton LocationRefused
    (Nothing, Failed) -> Set.singleton NoFix
    (Nothing, Idle) -> Set.empty
    (Nothing, Checking) -> Set.empty

-- | The advisories still to show, in a fixed order.
shownAdvisories
    :: Set Advisory
    -- ^ Those in force.
    -> Set Advisory
    -- ^ Those the user cleared.
    -> [Advisory]
shownAdvisories active cleared = Set.toAscList (active `Set.difference` cleared)

-- | The cleared advisories that are still in force: one that is no longer in force shows again if it returns.
stillCleared
    :: Set Advisory
    -- ^ Those the user cleared.
    -> Set Advisory
    -- ^ Those in force.
    -> Set Advisory
stillCleared = Set.intersection

-- | An advisory as the EUFD writes it.
advisoryText :: Advisory -> Text
advisoryText advisory = case advisory of
    LocationOff -> "LOCATION OFF"
    LocationRefused -> "LOCATION REFUSED"
    NoFix -> "NO GPS FIX"
