-- | What the user should know that the display doesn't otherwise show.
module Chartta.Advisories (Advisory (..), advisories, advisoryText) where

import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Archive (Kind, credit)
import Chartta.Fetch (Failure (..))
import Chartta.Tracking (Tracking (..), Trouble (..), lost)

-- | In the order they show in.
data Advisory
    = Position Trouble
    | NoFix
    | -- | The place at the display's center has no detailed map to fetch.
      NoDetail
    | -- | It has one, or may have, which didn't come.
      DetailNotReached
    | -- | Whose a map is.
      Credit Kind
    deriving (Eq, Ord, Show)

-- | Those in force at a time, with this trouble with the map there, and these
-- credits still to be shown.
advisories :: Double -> Tracking -> Maybe Failure -> Set Kind -> Set Advisory
advisories now tracking missing credits =
    Set.fromList $
        [Position trouble | Just trouble <- [tracking.trouble]]
            <> [NoFix | lost now tracking]
            <> [if why == NotServed then NoDetail else DetailNotReached | Just why <- [missing]]
            <> (Credit <$> Set.toList credits)

advisoryText :: Advisory -> Text
advisoryText = \case
    Position Off -> "LOCATION OFF"
    Position Refused -> "LOCATION REFUSED"
    NoFix -> "NO GPS FIX"
    NoDetail -> "NO MAP DETAIL HERE"
    DetailNotReached -> "MAP DOWNLOAD FAILED"
    Credit kind -> credit kind
