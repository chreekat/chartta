-- | The routes through the user's points, and how far along the current one
-- the user is.
module Chartta.Routes
    ( Plan (..)
    , unplanned
    , withPoints
    , Routes (..)
    , routeNames
    , noRoutes
    , theRoute
    , Navigation (..)
    , setOut
    , destination
    , via
    , insertAt
    , append
    , removeAt
    , removePoint
    , headTo
    , directTo
    , follow
    , empty
    , backwards
    )
where

import Data.List (elemIndex, elemIndices)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import Data.Text qualified as Text

import Chartta.Camera (Place)
import Chartta.Points (Points, Waypoint (..))

-- | All that the user has laid out.
data Plan = Plan
    { points :: Points
    , routes :: Routes
    , navigation :: Navigation
    }
    deriving (Eq, Show)

unplanned :: Plan
unplanned = Plan{points = Map.empty, routes = noRoutes, navigation = setOut}

data Routes = Routes
    { sequences :: Map Text [Int]
      -- ^ The numbers of each route's points, in the order to visit them.
    , current :: Text
      -- ^ The name of the one that navigation follows.
    }
    deriving (Eq, Show)

-- | There are always these.
routeNames :: [Text]
routeNames = Text.singleton <$> ['A' .. 'L']

noRoutes :: Routes
noRoutes = Routes{sequences = Map.fromList ((,[]) <$> routeNames), current = "A"}

-- | The current one.
theRoute :: Routes -> [Int]
theRoute routes = Map.findWithDefault [] routes.current routes.sequences

data Navigation = Navigation
    { leg :: Int
      -- ^ How many points of the route are behind: the next one's place in it.
    , direct :: Maybe Int
      -- ^ The point that a direct route goes to, whatever the route says.
    , origin :: Maybe Place
      -- ^ Where the way to the destination starts if no point of the route is
      -- before it: the first place that the phone was at then.
    }
    deriving (Eq, Show)

-- | At a route's start.
setOut :: Navigation
setOut = Navigation{leg = 0, direct = Nothing, origin = Nothing}

-- | The number of the point that navigation heads to, if it is still there.
destination :: Plan -> Maybe Int
destination plan = case plan.navigation.direct of
    Just index -> known index
    Nothing -> case drop plan.navigation.leg (theRoute plan.routes) of
        index : _ -> known index
        [] -> Nothing
    where
        known index = if index `Map.member` plan.points then Just index else Nothing

-- | The places of the route that are on the way to one of its points, as the
-- TSD measures it (DCS AH-64D manual, p. 312): to one ahead, those from the
-- next on; to one that is behind, those from the last one passed back. The way
-- is straight on a direct route, or to a point off the route.
via :: Plan -> Int -> [Place]
via plan index
    | Just _ <- plan.navigation.direct = []
    | Just ahead <- elemIndex index left = places (take ahead left)
    | Just back <- elemIndex index passed = places (take back passed)
    | otherwise = []
    where
        (before, left) = splitAt plan.navigation.leg (theRoute plan.routes)
        passed = reverse before
        places = mapMaybe (fmap (.place) . (`Map.lookup` plan.points))

-- | The same plan for these points: those that are gone leave every route, and
-- no direct route goes to them.
withPoints :: Points -> Plan -> Plan
withPoints points plan = foldr without plan{points} (Map.keys (plan.points `Map.difference` points))
    where
        without index now =
            now
                { routes = Routes{sequences = filter (/= index) <$> now.routes.sequences, current = now.routes.current}
                , navigation =
                    let Navigation{leg, direct, origin} = passing index now
                     in if direct == Just index
                            then Navigation{leg, direct = Nothing, origin = Nothing}
                            else Navigation{leg, direct, origin}
                }

-- | Navigation once a point has left the current route: to the same point as
-- before, or if that is the one, to the next.
passing :: Int -> Plan -> Navigation
passing index plan = shortened (elemIndices index (theRoute plan.routes)) plan.navigation

-- | Navigation once the points at these places in the route are gone.
shortened :: [Int] -> Navigation -> Navigation
shortened gone navigation = navigation{leg = navigation.leg - length (filter (< navigation.leg) gone)}

rerouted :: [Int] -> Navigation -> Plan -> Plan
rerouted route navigation plan =
    plan
        { routes =
            Routes
                { sequences = Map.insert plan.routes.current route plan.routes.sequences
                , current = plan.routes.current
                }
        , navigation
        }

-- | Puts a point into the current route, before the one that has this place in
-- it now. Navigation heads where it did, unless the new point is on the way
-- there: then it is next.
insertAt :: Int -> Int -> Plan -> Plan
insertAt place index plan = rerouted (before <> [index] <> rest) navigation plan
    where
        (before, rest) = splitAt place (theRoute plan.routes)
        navigation
            | place < plan.navigation.leg = plan.navigation{leg = plan.navigation.leg + 1}
            | otherwise = plan.navigation

-- | Puts a point at the current route's end, unless it is there.
append :: Int -> Plan -> Plan
append index plan
    | take 1 (reverse route) == [index] = plan
    | otherwise = rerouted (route <> [index]) plan.navigation plan
    where
        route = theRoute plan.routes

-- | Takes the point at this place out of the current route.
removeAt :: Int -> Plan -> Plan
removeAt place plan = rerouted (before <> drop 1 rest) (shortened [place | not (null rest)] plan.navigation) plan
    where
        (before, rest) = splitAt place (theRoute plan.routes)

-- | Takes a point out of the current route wherever that visits it.
removePoint :: Int -> Plan -> Plan
removePoint index plan = rerouted (filter (/= index) (theRoute plan.routes)) (passing index plan) plan

-- | Navigates on along the route from the point at this place in it, as if
-- those before it were passed.
headTo :: Int -> Plan -> Plan
headTo place plan = plan{navigation = setOut{leg = place}}

-- | Navigates to a point: along the route from there if it is on that, or else
-- by a direct route.
directTo :: Int -> Plan -> Plan
directTo index plan = case elemIndex index (theRoute plan.routes) of
    Just place -> headTo place plan
    Nothing -> plan{navigation = Navigation{leg = plan.navigation.leg, direct = Just index, origin = Nothing}}

-- | Makes the route of this name the current one, or if it is, starts it anew.
follow :: Text -> Plan -> Plan
follow name plan =
    plan
        { routes = Routes{sequences = plan.routes.sequences, current = name}
        , navigation = setOut{origin = plan.navigation.origin}
        }

-- | Takes all points out of the route of this name.
empty :: Text -> Plan -> Plan
empty name plan =
    plan
        { routes = Routes{sequences = Map.insert name [] plan.routes.sequences, current = plan.routes.current}
        , navigation = if name == plan.routes.current then plan.navigation{leg = 0} else plan.navigation
        }

-- | Turns the current route around. Navigation heads to the same point of it.
backwards :: Plan -> Plan
backwards plan = rerouted (reverse route) plan.navigation{leg = max 0 (length route - 1 - plan.navigation.leg)} plan
    where
        route = theRoute plan.routes
