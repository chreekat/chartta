-- | The plan: how long the way to a point should take, before any measurement.
module Chartta.Routes.Plan
    ( plannedKmh
    , plannedEte
    ) where

import Chartta.Numeric (roundHalfAway)
import Data.Time (NominalDiffTime)

-- | The planned walking speed, in km/h.
plannedKmh :: Double
plannedKmh = 4.0

-- | The planned time to cover a distance in kilometers, in whole seconds.
plannedEte :: Double -> NominalDiffTime
plannedEte km = fromIntegral (roundHalfAway (km / plannedKmh * 3600))
