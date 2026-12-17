-- | The navigation data the app saves, as stored documents.
module Chartta.Store.Nav
    ( ReadWaypoint (..)
    , waypointFrom
    , waypointDoc
    , routeFrom
    , routeDoc
    , routesFrom
    , routeDocs
    ) where

import Chartta.Geo (Place (..))
import Chartta.Points.Waypoint (PointType (..), Waypoint (..))
import Chartta.Routes.Route (Routes (..), routeNames)
import Data.Aeson (Object, Value (..), toJSON)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types (parseJSON, parseMaybe)
import Data.Foldable (toList)
import Data.List (find)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

-- | The stored name of a point type, fixed whatever the code calls it.
typeName :: PointType -> Text
typeName = \case
    PlainWaypoint -> "waypoint"
    Parking -> "parking"
    Start -> "start"
    Rest -> "rest"
    Night -> "night"
    End -> "end"

-- | A waypoint as read, and the members of its document this build did not understand, which it leaves alone.
data ReadWaypoint = ReadWaypoint
    { waypoint :: Waypoint
    , notUnderstood :: Set Text
    -- ^ The names of the document's members this build did not understand.
    }
    deriving stock (Eq, Show)

-- | The waypoint a document holds; 'Nothing' when its core, the position every version writes, does not read, the
-- document being damaged. A label or type it does not understand leaves the waypoint unnamed or plain, and is
-- named among those not understood.
waypointFrom
    :: Int
    -- ^ The waypoint's number.
    -> Object
    -> Maybe ReadWaypoint
waypointFrom index doc = do
    lat <- member "lat" >>= number
    lon <- member "lon" >>= number
    if abs lat > 90 || abs lon > 180
        then Nothing
        else
            Just
                ReadWaypoint
                    { waypoint = Waypoint{index, position = Place{lat, lon}, label, pointType}
                    , notUnderstood = Set.fromList (["label" | not labelRead] <> ["type" | not typeRead])
                    }
  where
    -- A member of the document, unless it is null.
    member name = find (/= Null) (KeyMap.lookup name doc)
    (label, labelRead) = case member "label" of
        Nothing -> (Nothing, True)
        Just (String text) -> (Just text, True)
        Just _ -> (Nothing, False)
    (pointType, typeRead) = case member "type" of
        Nothing -> (PlainWaypoint, True)
        Just (String name) | Just named <- find ((== name) . typeName) [minBound ..] -> (named, True)
        Just _ -> (PlainWaypoint, False)

-- | The number a JSON value is, if it is one.
number :: Value -> Maybe Double
number = \case
    value@(Number _) -> parseMaybe parseJSON value
    _ -> Nothing

-- | A waypoint as its stored document; an unnamed one's label null.
waypointDoc :: Waypoint -> Object
waypointDoc waypoint =
    KeyMap.fromList
        [ ("lat", toJSON waypoint.position.lat)
        , ("lon", toJSON waypoint.position.lon)
        , ("label", maybe Null String waypoint.label)
        , ("type", String (typeName waypoint.pointType))
        ]

-- | The route a document holds, as waypoint numbers in order; empty when its core, that list, does not read, the
-- document being damaged.
routeFrom :: Object -> [Int]
routeFrom doc = case KeyMap.lookup "points" doc of
    Just (Array points) -> fromMaybe [] (traverse (parseMaybe parseJSON) (toList points))
    _ -> []

-- | A route as its stored document.
routeDoc :: [Int] -> Object
routeDoc route = KeyMap.singleton "points" (toJSON route)

-- | The routes in documents by name.
routesFrom
    :: Map Text Object
    -> Int
    -- ^ The place in 'routeNames' of the current route.
    -> Routes
routesFrom docs current =
    Routes{sequences = [maybe [] routeFrom (Map.lookup name docs) | name <- routeNames], current}

-- | The routes as stored documents, by name.
routeDocs :: Routes -> Map Text Object
routeDocs routes = Map.fromList (zip routeNames (map routeDoc routes.sequences))
