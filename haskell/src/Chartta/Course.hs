-- | How the current route is drawn on the map, and a direct route with it.
module Chartta.Course (Course (..), course, Chevron (..), chevrons, chevron, chevronName) where

import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Text (Text)

import Chartta.Camera (Place (..), Point (..), Size (..), World (..), placeOf, worldOf)
import Chartta.Drawing (Shape (..), Stroke (..))
import Chartta.Look (Color)
import Chartta.Points (Waypoint (..))
import Chartta.Routes
import Chartta.Symbols (Symbol (..))

data Course = Course
    { ink :: Color
    , line :: [Place]
      -- ^ Through the current route's points.
    , target :: Maybe Place
      -- ^ Where a direct route goes. The other is drawn faint beside it.
    , from :: Maybe Place
      -- ^ Where that starts: the phone's place.
    }
    deriving (Eq, Show)

course :: Color -> Maybe Place -> Plan -> Course
course ink here plan =
    Course{ink, line = mapMaybe placed (theRoute plan.routes), target, from = here <* target}
    where
        target = placed =<< plan.navigation.direct
        placed index = (.place) <$> Map.lookup index plan.points

-- | A mark halfway along a leg of the route, for which way that goes.
data Chevron = Chevron
    { at :: Place
    , heading :: Double
      -- ^ In degrees clockwise from north, as the map has it.
    }
    deriving (Eq, Show)

-- | One for each leg of the route through these places.
chevrons :: [Place] -> [Chevron]
chevrons places = zipWith between places (drop 1 places)
    where
        between a b =
            Chevron
                { at = (placeOf (World 0 ((ay + by) / 2))){lon = (a.lon + b.lon) / 2}
                , heading = atan2 (bx - ax) (ay - by) * 180 / pi
                }
            where
                World ax ay = worldOf a
                World bx by = worldOf b

chevronName :: Text
chevronName = "chevron"

-- | Pointing up, its line as wide as the route's.
chevron :: Color -> Symbol
chevron ink =
    Symbol
        { name = chevronName
        , size = Size{width = 14, height = 14}
        , shapes = [Lines [Point{x = 2.1, y = 10.5}, Point{x = 7, y = 4.2}, Point{x = 11.9, y = 10.5}] (Stroke ink 2.5)]
        }
