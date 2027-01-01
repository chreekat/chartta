-- | RT MENU: all routes side by side, to make one the current one, empty one, or
-- turn the current one around.
module Chartta.RouteMenu
    ( Picking (..)
    , RoutesAction (..)
    , pressRoutes
    , Band (..)
    , Column (..)
    , band
    , columnsShown
    , lastStart
    )
where

import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)

import Chartta.Camera (Place)
import Chartta.Geo (pathKm)
import Chartta.Points (Points, Waypoint (..))
import Chartta.Routes

-- | What a press on a route is for.
data Picking
    = -- | NEW: it becomes the current one.
      Following
    | -- | DELETE: YES or NO is asked of this one then.
      Emptying (Maybe Text)
    deriving (Eq, Show)

data RoutesAction
    = -- | NEW.
      PickToFollow
    | -- | DELETE.
      PickToEmpty
    | -- | The route of this name.
      PressColumn Text
    | -- | YES.
      EmptyRoute
    | -- | NO.
      KeepRoute
    | ReverseRoute
    deriving (Eq, Ord, Show)

pressRoutes :: RoutesAction -> (Plan, Picking) -> (Plan, Picking)
pressRoutes action (plan, picking) = case (action, picking) of
    (PickToFollow, _) -> (plan, Following)
    (PickToEmpty, _) -> (plan, Emptying Nothing)
    (PressColumn name, Following) -> (follow name plan, Following)
    (PressColumn name, Emptying _) -> (plan, Emptying (Just name))
    (EmptyRoute, Emptying (Just name)) -> (empty name plan, Following)
    (EmptyRoute, _) -> (plan, picking)
    (KeepRoute, _) -> (plan, Following)
    (ReverseRoute, _) -> (backwards plan, picking)

-- | What of the routes there is to see.
data Band = Band
    { page, pages :: Int
      -- ^ From 1; that of the first column.
    , columns :: [Column]
    , open :: Bool
      -- ^ The current route has points for the map to show.
    }
    deriving (Eq, Show)

data Column = Column
    { order :: Int
      -- ^ How many are before it.
    , name :: Text
    , boxed :: Bool
      -- ^ It is the one that YES would empty, or else the current one.
    , current :: Bool
    , lines :: [Text]
    }
    deriving (Eq, Show)

-- | Scrolled by so many columns.
band :: Double -> Picking -> Plan -> Band
band scrolled picking plan =
    Band
        { page = round scrolled `div` columnsShown + 1
        , pages = (length routeNames + columnsShown - 1) `div` columnsShown
        , columns =
            [ Column
                { order
                , name
                , boxed = name == marked
                , current = name == plan.routes.current
                , lines = summary plan.points (Map.findWithDefault [] name plan.routes.sequences)
                }
            | (order, name) <- take (columnsShown + 1) (drop (floor scrolled) (zip [0 ..] routeNames))
            ]
        , open = any (`Map.member` plan.points) (theRoute plan.routes)
        }
    where
        marked = case picking of
            Emptying (Just name) -> name
            _ -> plan.routes.current

-- | How many points a route has and how long it is, in kilometers, or under 200
-- m in meters.
summary :: Points -> [Int] -> [Text]
summary points route
    | null places = []
    | otherwise = ["PTS", Text.pack (show (min 999 (length places))), ""] <> long
    where
        places = mapMaybe (fmap (.place) . (`Map.lookup` points)) route :: [Place]
        km = pathKm places
        long
            | km < 0.2 = ["M", Text.pack (show (round (km * 1000) :: Int))]
            | otherwise = ["KM", Text.pack (showFFloat (Just 1) (min 999.9 km) "")]

columnsShown :: Int
columnsShown = 4

-- | The first of the columns shown when the last route is the last.
lastStart :: Int
lastStart = length routeNames - columnsShown
