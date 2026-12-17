-- | Following the route: where navigation heads, and how it moves on.
module Chartta.Routes.Navigation
    ( Navigation (..)
    , initialNavigation
    , destination
    , routeVia
    , arrivalRadiusKm
    , passingReachKm
    , arrive
    , commandHeading
    , afterInsert
    , afterRemoval
    ) where

import Chartta.Geo (Place (..), distanceKm)
import Chartta.Geo.Declination (magneticBearing)
import Chartta.Points.Waypoint (Waypoint (..), waypointNumbered)
import Control.Applicative ((<|>))
import Data.List (elemIndex, (!?))
import Data.Maybe (isNothing, mapMaybe)
import Data.Time (UTCTime)

-- | Where navigation stands along the route.
data Navigation = Navigation
    { leg :: Int
    -- ^ The route position of the next route point; the route's length when none is left ahead.
    , direct :: Maybe Int
    -- ^ The waypoint a direct route goes to, if one is set.
    , origin :: Maybe Place
    -- ^ Where the way to the destination starts when no route point comes before it: the phone's first position
    -- once it was set.
    }
    deriving stock (Eq, Show)

-- | At the route's start, with no direct route and no origin.
initialNavigation :: Navigation
initialNavigation = Navigation{leg = 0, direct = Nothing, origin = Nothing}

-- | The waypoint navigation heads to along a route: a direct route's, or else the route's next point; 'Nothing'
-- when there is neither.
destination :: Navigation -> [Int] -> Maybe Int
destination navigation route = navigation.direct <|> (route !? navigation.leg)

-- | The route points on the way from the phone to a waypoint along a route, as the TSD measures a route point
-- (DCS AH-64D manual, p. 312): to a point ahead, those from the next one on; to one passed, those from the last
-- one passed back. The nearest visit ahead wins, else the nearest passed. None, the way being straight, under a
-- direct route or when the route does not visit the waypoint.
routeVia
    :: Navigation
    -> [Int]
    -- ^ The route.
    -> [Waypoint]
    -> Int
    -- ^ The waypoint's index.
    -> [Place]
routeVia navigation route waypoints index
    | Just _ <- navigation.direct = []
    | navigation.leg > length route = []
    | otherwise = mapMaybe (fmap (.position) . waypointNumbered waypoints) via
  where
    (passed, ahead) = splitAt navigation.leg route
    via = case (elemIndex index ahead, elemIndex index (reverse passed)) of
        (Just before, _) -> take before ahead
        (_, Just since) -> take since (reverse passed)
        _ -> []

-- | How near the destination, past its threshold, counts as there.
arrivalRadiusKm :: Double
arrivalRadiusKm = 0.02

-- | How far to either side of the destination passing it counts as there.
passingReachKm :: Double
passingReachKm = 0.1

-- | Navigation once the phone moves: there at its destination, navigation goes on along the route to the point
-- after it, a direct route ending. The phone is there on crossing the point's threshold within 'passingReachKm',
-- or within 'arrivalRadiusKm' of the point beyond it, as the TSD sequences a route (DCS AH-64D manual, p. 310):
-- see 'threshold'. A point with none after it, a direct route's off the route or the route's last, is never
-- passed: it stays the destination. Nor is one without a way in.
arrive
    :: Navigation
    -> [Int]
    -- ^ The route.
    -> [Waypoint]
    -> Maybe Place
    -- ^ Where the phone was before, if known.
    -> Place
    -- ^ Where the phone is.
    -> Navigation
arrive navigation route waypoints previous here = case destinationIn navigation route waypoints of
    Nothing -> navigation
    Just target
        | there target, Just at <- position -> Navigation{leg = at + 1, direct = Nothing, origin = Nothing}
        | isNothing from -> navigation{origin = Just here}
        | otherwise -> navigation
  where
    -- The route position of the destination, if the route visits it.
    position = case navigation.direct of
        Just direct -> elemIndex direct route
        Nothing -> Just navigation.leg
    positionOf at = (.position) <$> (route !? at >>= waypointNumbered waypoints)
    from =
        (if isNothing navigation.direct then position >>= positionOf . subtract 1 else Nothing)
            <|> navigation.origin
    next = position >>= positionOf . (+ 1)
    there target = case (from, next) of
        (Just wayIn, Just wayOut) | Just gate <- threshold wayIn target.position wayOut ->
            any (\was -> crossed gate was here) previous
                || (distanceKm here target.position <= arrivalRadiusKm && beyond gate here)
        _ -> False

-- | The threshold through a point, as the TSD's for a route point (DCS AH-64D manual, p. 310): on the outside of
-- a turn it is square to the way in; on the inside, it bisects the turn. Without a turn, it is square to the way
-- in on both sides. 'Nothing' when the way in starts at the point.
threshold
    :: Place
    -- ^ Where the way in comes from.
    -> Place
    -- ^ The point.
    -> Place
    -- ^ Where the way goes on to.
    -> Maybe Threshold
threshold from point next = do
    back <- unit (local point from)
    let left = Vector{x = negate back.y, y = back.x}
        right = Vector{x = back.y, y = negate back.x}
        bisector = unit (local point next) >>= unit . plus back
    Just $ case bisector of
        -- A turn, not straight on nor back.
        Just inside
            | abs (cross inside back) > 1e-6 ->
                if dot left inside < 0
                    then Threshold{point, back, left, right = inside}
                    else Threshold{point, back, left = inside, right}
        _ -> Threshold{point, back, left, right}

-- | A route point's threshold: a ray from the point to each side of the way in.
data Threshold = Threshold
    { point :: Place
    , back :: Vector
    -- ^ The direction the way in comes from, of length one.
    , left :: Vector
    -- ^ The ray to the left of 'back', of length one.
    , right :: Vector
    -- ^ The ray to the right of 'back', of length one.
    }

-- | Whether a move reaches the threshold from the way in's side, within 'passingReachKm' of the point.
crossed
    :: Threshold
    -> Place
    -- ^ Where the move starts.
    -> Place
    -- ^ Where the move ends.
    -> Bool
crossed gate previous here =
    any reaches [gate.left, gate.right]
  where
    a = local gate.point previous
    b = local gate.point here
    reaches ray =
        -- From the way in's side, ending on the threshold or past it.
        sideA * behind > 0 && sideB * behind <= 0 && along >= 0 && along <= passingReachKm
      where
        behind = signum (cross ray gate.back)
        sideA = cross ray a
        sideB = cross ray b
        crossing = a `plus` scale (sideA / (sideA - sideB)) (b `minus` a)
        along = dot crossing ray

-- | Whether a place is past the threshold, on the side away from the way in.
beyond :: Threshold -> Place -> Bool
beyond gate here
    -- On the way in's line: beyond only on the far side of the point.
    | side == 0 = dot b gate.back < 0
    | otherwise = cross ray b * cross ray gate.back < 0
  where
    b = local gate.point here
    side = cross gate.back b
    ray = if side > 0 then gate.left else gate.right

-- | Kilometers per degree of latitude.
kmPerDegree :: Double
kmPerDegree = 111.32

-- | A flat vector, in kilometers east and north.
data Vector = Vector
    { x :: Double
    , y :: Double
    }

-- | A place in flat kilometers from a point: flat enough this close.
local
    :: Place
    -- ^ The point.
    -> Place
    -> Vector
local point p =
    Vector{x = (p.lon - point.lon) * kmPerLon, y = (p.lat - point.lat) * kmPerDegree}
  where
    kmPerLon = kmPerDegree * cos (point.lat * pi / 180)

plus :: Vector -> Vector -> Vector
plus a b = Vector{x = a.x + b.x, y = a.y + b.y}

minus :: Vector -> Vector -> Vector
minus a b = Vector{x = a.x - b.x, y = a.y - b.y}

scale :: Double -> Vector -> Vector
scale k a = Vector{x = a.x * k, y = a.y * k}

dot :: Vector -> Vector -> Double
dot a b = a.x * b.x + a.y * b.y

cross :: Vector -> Vector -> Double
cross a b = a.x * b.y - a.y * b.x

-- | A vector scaled to length one; 'Nothing' if it has none.
unit :: Vector -> Maybe Vector
unit a
    | size == 0 = Nothing
    | otherwise = Just (scale (1 / size) a)
  where
    size = sqrt (dot a a)

-- | The magnetic bearing from the phone to navigation's destination, in degrees; 'Nothing' without either.
commandHeading
    :: Navigation
    -> [Int]
    -- ^ The route.
    -> [Waypoint]
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> UTCTime
    -- ^ When the compass is read.
    -> Maybe Double
commandHeading navigation route waypoints here date = do
    from <- here
    target <- destinationIn navigation route waypoints
    Just (magneticBearing from target.position date)

destinationIn :: Navigation -> [Int] -> [Waypoint] -> Maybe Waypoint
destinationIn navigation route waypoints = destination navigation route >>= waypointNumbered waypoints

-- | Navigation once a point is inserted into the route at a position: still heading to the same route point,
-- unless the point went in its place, between the phone and it, and so comes next.
afterInsert :: Navigation -> Int -> Navigation
afterInsert navigation position
    | position < navigation.leg = navigation{leg = navigation.leg + 1}
    | otherwise = navigation

-- | Navigation once the points at some route positions are removed: still heading to the same route point, or, if
-- it went, to the one after it.
afterRemoval :: Navigation -> [Int] -> Navigation
afterRemoval navigation positions = navigation{leg = navigation.leg - length (filter (< navigation.leg) positions)}
