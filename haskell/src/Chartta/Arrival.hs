-- | When navigation goes on to the next point of the route: as the TSD does it
-- (DCS AH-64D manual, p. 310).
module Chartta.Arrival (arrive) where

import Data.List (elemIndex)
import Data.Map.Strict qualified as Map

import Chartta.Camera (Place (..))
import Chartta.Geo (distanceKm)
import Chartta.Points (Waypoint (..))
import Chartta.Routes

-- | Navigation once the phone is at a place, given where it was before. At its
-- destination, it goes on along the route to the point after that, and a direct
-- route is over. The phone is there once it crosses the point's threshold
-- within 'reachKm' of it, or is past that and within 'nearKm'. The route's last
-- point is never passed, nor is one that no direct route's way goes on from:
-- it stays the destination.
arrive :: Maybe Place -> Place -> Plan -> Navigation
arrive before here plan = case placeOf =<< destination plan of
    Nothing -> navigation
    Just target
        | Just from <- wayIn
        , Just next <- placeAt . (+ 1) =<< position
        , Just threshold <- thresholdAt from target next
        , maybe False (\was -> crossed threshold was here) before
            || distanceKm here target <= nearKm && beyond threshold here ->
            setOut{leg = maybe 0 (+ 1) position}
        | Nothing <- wayIn -> Navigation{leg = navigation.leg, direct = navigation.direct, origin = Just here}
        | otherwise -> navigation
    where
        navigation = plan.navigation
        route = theRoute plan.routes
        placeOf index = (.place) <$> Map.lookup index plan.points
        placeAt at
            | at >= 0, index : _ <- drop at route = placeOf index
            | otherwise = Nothing
        -- Of the destination in the route, if that visits it.
        position = maybe (Just navigation.leg) (`elemIndex` route) navigation.direct
        wayIn = case navigation.direct of
            Nothing | Just from <- placeAt (navigation.leg - 1) -> Just from
            _ -> navigation.origin

-- | How near a point, past its threshold, is there.
nearKm :: Double
nearKm = 0.03

-- | How far to either side of a point passing it still counts.
reachKm :: Double
reachKm = 0.15

-- | A flat way in kilometers, east and north.
data Way = Way Double Double

along, across :: Way -> Way -> Double
along (Way x y) (Way x' y') = x * x' + y * y'
-- Positive if the second is to the left of the first.
across (Way x y) (Way x' y') = x * y' - y * x'

plus :: Way -> Way -> Way
plus (Way x y) (Way x' y') = Way (x + x') (y + y')

times :: Double -> Way -> Way
times by (Way x y) = Way (by * x) (by * y)

-- | Of length one, unless it has none.
unit :: Way -> Maybe Way
unit way
    | size == 0 = Nothing
    | otherwise = Just (times (1 / size) way)
    where
        size = sqrt (along way way)

-- | The line that passing a point crosses: a ray to each side of the way in.
data Threshold = Threshold
    { local :: Place -> Way
      -- ^ A place as the way there from the point.
    , back :: Way
      -- ^ To where the way in comes from.
    , rays :: [Way]
    }

-- | That of a point between two others: square to the way in, but on the inside
-- of a turn halving that. Nothing if the way in has no length.
thresholdAt :: Place -> Place -> Place -> Maybe Threshold
thresholdAt from point next = do
    back <- unit (local from)
    let Way x y = back
        left = Way (-y) x
        right = Way y (-x)
        inside = do
            out <- unit (local next)
            it <- unit (out `plus` back)
            -- Else the route goes straight on, or straight back.
            if abs (it `across` back) > 1e-6 then Just it else Nothing
        rays = case inside of
            Just it -> [it, if left `along` it < 0 then left else right]
            Nothing -> [left, right]
    pure Threshold{local, back, rays}
    where
        -- The Earth is flat enough this close.
        local place =
            Way ((place.lon - point.lon) * perDegree * cos (point.lat * pi / 180)) ((place.lat - point.lat) * perDegree)
        perDegree = 111.32

-- | Whether the way between two places gets to the threshold from the side of the
-- way in, near enough to the point.
crossed :: Threshold -> Place -> Place -> Bool
crossed threshold from to = any crosses threshold.rays
    where
        a = threshold.local from
        b = threshold.local to
        crosses ray = sideA > 0 && sideB <= 0 && far >= 0 && far <= reachKm
            where
                side way = signum (ray `across` threshold.back) * (ray `across` way)
                sideA = side a
                sideB = side b
                far = (a `plus` times (sideA / (sideA - sideB)) (b `plus` times (-1) a)) `along` ray

-- | Whether a place is on the threshold's other side.
beyond :: Threshold -> Place -> Bool
beyond threshold place
    | side == 0 = at `along` threshold.back < 0
    | otherwise =
        or
            [ (ray `across` at) * (ray `across` threshold.back) < 0
            | ray <- threshold.rays
            , signum (threshold.back `across` ray) == side
            ]
    where
        at = threshold.local place
        side = signum (threshold.back `across` at)
