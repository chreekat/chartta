-- | What the user should know that the display doesn't otherwise show.
module Chartta.Advisories (Advisory (..), advisories, advisoryText) where

import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Archive (Kind, credit)
import Chartta.Tracking (Tracking (..), Trouble (..), lost)

-- | In the order they show in.
data Advisory
    = Position Trouble
    | NoFix
    | -- | Whose a map is.
      Credit Kind
    deriving (Eq, Ord, Show)

-- | Those in force at a time, with these credits still to be shown.
advisories :: Double -> Tracking -> Set Kind -> Set Advisory
advisories now tracking credits =
    Set.fromList $
        [Position trouble | Just trouble <- [tracking.trouble]]
            <> [NoFix | lost now tracking]
            <> (Credit <$> Set.toList credits)

advisoryText :: Advisory -> Text
advisoryText = \case
    Position Off -> "LOCATION OFF"
    Position Refused -> "LOCATION REFUSED"
    NoFix -> "NO GPS FIX"
    Credit kind -> credit kind
