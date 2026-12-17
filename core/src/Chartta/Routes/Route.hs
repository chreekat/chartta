-- | The route: waypoints in the order they are to be visited, as their indexes.
module Chartta.Routes.Route
    ( routeNames
    , Routes (..)
    , initialRoutes
    , currentRoute
    , currentName
    , withSequence
    , withRoute
    , withCurrent
    , leaving
    , insertIntoRoute
    , leaveRoute
    ) where

import Data.List ((!?))
import Data.Maybe (fromMaybe)
import Data.Text (Text)

-- | The routes' names, in the order the route menu lists them.
routeNames :: [Text]
routeNames = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L"]

-- | Every route, and the one navigation follows.
data Routes = Routes
    { sequences :: [[Int]]
    -- ^ Each route's waypoint indexes, by its place in 'routeNames'.
    , current :: Int
    -- ^ The place in 'routeNames' of the route navigation follows.
    }
    deriving stock (Eq, Show)

-- | Every route empty, the first current.
initialRoutes :: Routes
initialRoutes = Routes{sequences = [] <$ routeNames, current = 0}

-- | The current route.
currentRoute :: Routes -> [Int]
currentRoute routes = fromMaybe [] (routes.sequences !? routes.current)

-- | The current route's name.
currentName :: Routes -> Text
currentName routes = fromMaybe "" (routeNames !? routes.current)

-- | The routes with one of them set to a sequence.
withSequence
    :: Routes
    -> Int
    -- ^ The route's place in 'routeNames'.
    -> [Int]
    -> Routes
withSequence routes index route =
    routes{sequences = [if i == index then route else s | (i, s) <- zip [0 ..] routes.sequences]}

-- | The routes with the current one set to a sequence.
withRoute :: Routes -> [Int] -> Routes
withRoute routes = withSequence routes routes.current

-- | The routes with the one at a place in 'routeNames' current.
withCurrent :: Routes -> Int -> Routes
withCurrent routes index = routes{current = index}

-- | The routes without any visit to the waypoint of an index.
leaving :: Routes -> Int -> Routes
leaving routes index = routes{sequences = map (`leaveRoute` index) routes.sequences}

-- | A route with a waypoint at a position, the points from there on moving one later.
insertIntoRoute
    :: [Int]
    -> Int
    -- ^ The position; it may be the route's length, its end.
    -> Int
    -- ^ The waypoint's index.
    -> [Int]
insertIntoRoute route position index =
    before <> [index] <> after
  where
    (before, after) = splitAt position route

-- | A route without any visit to the waypoint of an index.
leaveRoute :: [Int] -> Int -> [Int]
leaveRoute route index = filter (/= index) route
