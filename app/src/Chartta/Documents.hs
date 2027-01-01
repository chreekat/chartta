-- | The user's points and routes as documents in the store. Builds of the app share them,
-- and each writes only what it understands: ARCHITECTURE.md, decision 8.
module Chartta.Documents
    (Document, Edits (..), unchanged, editsOf, edited, Changes (..), pointFrom, pointDocument, routesFrom, routeDocuments)
where

import Data.Aeson (Value (..), toJSON, withObject, (.:), (.:?))
import Data.Aeson.Key (fromText)
import Data.Aeson.Types (Parser, parseJSON, parseMaybe)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)

import Chartta.Camera (Place (..))
import Chartta.Points (PointType (..), Waypoint (..))
import Chartta.Routes (Routes (..), noRoutes, routeNames)

-- | A document's members.
type Document = Map Text Value

-- | What a save does to the documents under their keys.
data Edits key = Edits
    { patches :: Map key Document
      -- ^ The members to write: null removes one.
    , deleted :: Set key
    }
    deriving (Eq, Show)

-- | What a save writes.
data Changes = Changes
    { settings :: Document
    , points :: Edits Int
    , routes :: Edits Text
    }
    deriving (Eq, Show)

unchanged :: Edits key
unchanged = Edits{patches = Map.empty, deleted = Set.empty}

-- | What makes the documents of the last save into these, except that members
-- not understood stay as they are, unless the document is new.
editsOf :: Ord key => Map key (Set Text) -> Map key Document -> Map key Document -> Edits key
editsOf notUnderstood before after =
    Edits
        { patches = Map.filter (not . Map.null) (Map.mapWithKey patch after)
        , deleted = Map.keysSet (before `Map.difference` after)
        }
    where
        patch key document = case Map.lookup key before of
            Nothing -> document
            Just old ->
                ( Map.differenceWith changed document old
                    <> (Null <$ Map.filter (/= Null) (old `Map.difference` document))
                )
                    `Map.withoutKeys` Map.findWithDefault Set.empty key notUnderstood
        changed new old = if new == old then Nothing else Just new

-- | The documents once they are edited, with null for a member removed.
edited :: Ord key => Edits key -> Map key Document -> Map key Document
edited edits documents = Map.unionWith (<>) edits.patches documents `Map.withoutKeys` edits.deleted

-- | What the store calls each type, whatever the code does.
typeNames :: [(PointType, Text)]
typeNames = [(kind, named kind) | kind <- [minBound ..]]
    where
        named = \case
            Start -> "start"
            Break -> "rest"
            End -> "end"
            NightStop -> "night"
            Parking -> "parking"
            Plain -> "waypoint"

-- | The point that a document holds, and which of its members this build
-- doesn't understand: without such a label or type, the point is unnamed or
-- plain. None is in a document without a place, which every build writes.
pointFrom :: Value -> Maybe (Waypoint, Set Text)
pointFrom value = do
    place <-
        parseMaybe
            (withObject "point" (\o -> Place <$> (within 90 =<< o .: "lat") <*> (within 180 =<< o .: "lon")))
            value
    let (label, noLabel) = member "label" parseJSON
        (kind, noKind) = member "type" $ \it -> do
            name <- parseJSON it
            maybe (fail "another type") pure (lookup name [(name', kind') | (kind', name') <- typeNames])
    pure (Waypoint{place, label, kind = maybe Plain id kind}, noLabel <> noKind)
    where
        -- Else null would be read as not a number.
        within :: Double -> Value -> Parser Double
        within most = \case
            number@(Number _) -> parseJSON number >>= \n -> if abs n <= most then pure n else fail "out of range"
            _ -> fail "not a number"
        member :: Text -> (Value -> Parser a) -> (Maybe a, Set Text)
        member name parser = case parseMaybe (withObject "point" (.:? key)) value of
            Just (Just it) -> maybe (Nothing, Set.singleton name) ((,Set.empty) . Just) (parseMaybe parser it)
            _ -> (Nothing, Set.empty)
            where
                key = fromText name

pointDocument :: Waypoint -> Document
pointDocument waypoint =
    Map.fromList
        [ ("lat", toJSON waypoint.place.lat)
        , ("lon", toJSON waypoint.place.lon)
        , ("label", toJSON waypoint.label)
        , ("type", toJSON (lookup waypoint.kind typeNames))
        ]

-- | The routes in the documents under their names, the first of them current,
-- and the names of those whose points this build can't read: they are empty.
routesFrom :: Map Text Value -> (Routes, Set Text)
routesFrom documents =
    ( noRoutes
        { sequences = Map.fromList [(name, Map.findWithDefault [] name (Map.mapMaybe id read')) | name <- routeNames]
        }
    , Map.keysSet (Map.filter (== Nothing) read')
    )
    where
        read' = parseMaybe (withObject "route" (.: "points")) <$> documents

routeDocuments :: Routes -> Map Text Document
routeDocuments routes = Map.singleton "points" . toJSON <$> routes.sequences
