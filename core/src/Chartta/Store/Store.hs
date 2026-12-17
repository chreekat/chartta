-- | The app's saved state, in SQLite, readable by every version of the app and kept whole by every version's
-- writes; ARCHITECTURE.md's decision 8 has the rule.
module Chartta.Store.Store
    ( openStore
    , bootstrap
    , DocTable (..)
    , readSettings
    , writeSettings
    , readDocs
    , writeDocs
    , DocsChange (..)
    , docsChanged
    ) where

import Control.Exception (bracket, bracketOnError, finally)
import Control.Monad (unless)
import Data.Aeson (Object, Value (..), decodeStrict, encode)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Foldable (for_, traverse_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Database.SQLite3 (Database, SQLData (..), Statement, StepResult (..))
import Database.SQLite3 qualified as SQLite

-- | Opens the store in a file, creating the file and any table it lacks.
openStore :: FilePath -> IO Database
openStore path =
    bracketOnError (SQLite.open (Text.pack path)) SQLite.close $ \db -> do
        bootstrap db
        pure db

-- | Gives a database every table this build reads, adding those it lacks and leaving every other table and row as
-- it is.
bootstrap :: Database -> IO ()
bootstrap db = do
    -- A setting's value is JSON; see writeSettings.
    SQLite.exec db "CREATE TABLE IF NOT EXISTS setting (key TEXT PRIMARY KEY, value TEXT NOT NULL)"
    -- A row's doc is a JSON object; see writeDocs.
    traverse_ (SQLite.exec db) [createTable WaypointTable, createTable RouteTable]
  where
    createTable :: DocTable k -> Text
    createTable table =
        ("CREATE TABLE IF NOT EXISTS " <> tableName table <> " ")
            <> ("(" <> keyColumn table <> " " <> keyType table <> " PRIMARY KEY, doc TEXT NOT NULL)")

-- | A table of JSON documents, each under its key, of the type the table is indexed by.
data DocTable k where
    -- | The waypoints, by number.
    WaypointTable :: DocTable Int
    -- | The routes, by name.
    RouteTable :: DocTable Text

tableName :: DocTable k -> Text
tableName table = case table of
    WaypointTable -> "waypoint"
    RouteTable -> "route"

-- | The name of a table's key column.
keyColumn :: DocTable k -> Text
keyColumn table = case table of
    WaypointTable -> "id"
    RouteTable -> "name"

-- | The SQL type of a table's key column.
keyType :: DocTable k -> Text
keyType table = case table of
    WaypointTable -> "INTEGER"
    RouteTable -> "TEXT"

-- | A key as its table's key column holds it.
keyData :: DocTable k -> k -> SQLData
keyData table key = case table of
    WaypointTable -> SQLInteger (fromIntegral key)
    RouteTable -> SQLText key

-- | The key a table's key column holds, if it is of the table's type.
keyFrom :: DocTable k -> SQLData -> Maybe k
keyFrom table column = case (table, column) of
    (WaypointTable, SQLInteger key) -> Just (fromIntegral key)
    (RouteTable, SQLText key) -> Just key
    _ -> Nothing

-- | Every setting in the store by key, its value decoded from JSON; one that does not decode is left out.
readSettings :: Database -> IO Object
readSettings db = do
    rows <- select db "SELECT key, value FROM setting"
    pure . KeyMap.fromList $
        [(Key.fromText key, value) | [SQLText key, column] <- rows, Just value <- [decoded column]]

-- | A column's text decoded from JSON, if it is JSON.
decoded :: SQLData -> Maybe Value
decoded column = case column of
    SQLText text -> decodeStrict (encodeUtf8 text)
    _ -> Nothing

-- | A value as JSON text.
encoded :: Value -> SQLData
encoded value = SQLText (decodeUtf8 (LazyByteString.toStrict (encode value)))

-- | Saves settings into the store in one transaction, each value merged into the one stored under its key as a
-- JSON merge patch: an object keeps the members this build does not write and loses those it sets null, and any
-- other value replaces the stored one. Keys not among the settings stay as they are.
writeSettings :: Database -> Object -> IO ()
writeSettings db settings =
    unless (KeyMap.null settings) $
        bracket (SQLite.prepare db upsert) SQLite.finalize $ \statement ->
            transaction db $
                for_ (KeyMap.toList settings) $ \(key, value) ->
                    execute statement [SQLText (Key.toText key), encoded value]
  where
    upsert =
        "INSERT INTO setting (key, value) VALUES (?1, json_patch('{}', ?2)) "
            <> "ON CONFLICT (key) DO UPDATE SET value = CASE "
            <> "WHEN json_valid(value) THEN json_patch(value, json(?2)) "
            <> "ELSE excluded.value END"

-- | Every document in a table by its key; one that is not a JSON object is left out.
readDocs :: Ord k => Database -> DocTable k -> IO (Map k Object)
readDocs db table = do
    rows <- select db ("SELECT " <> keyColumn table <> ", doc FROM " <> tableName table)
    pure . Map.fromList $
        [ (key, doc)
        | [column, text] <- rows
        , Just key <- [keyFrom table column]
        , Just (Object doc) <- [decoded text]
        ]

-- | Saves into a table of the store, in one transaction, each patch merged into the document under its key as a
-- JSON merge patch (members it lacks stay, and a null member is removed), and removes the documents deleted.
writeDocs
    :: Database
    -> DocTable k
    -> Map k Object
    -- ^ The patches, by key.
    -> Set k
    -- ^ The keys of the documents to remove.
    -> IO ()
writeDocs db table patches deleted =
    unless (Map.null patches && Set.null deleted) $
        bracket (SQLite.prepare db upsert) SQLite.finalize $ \upserting ->
            bracket (SQLite.prepare db delete) SQLite.finalize $ \deleting ->
                transaction db $ do
                    for_ (Map.toList patches) $ \(key, patch) ->
                        execute upserting [keyData table key, encoded (Object patch)]
                    for_ deleted $ \key ->
                        execute deleting [keyData table key]
  where
    upsert =
        ("INSERT INTO " <> tableName table <> " (" <> keyColumn table <> ", doc) ")
            <> "VALUES (?1, json_patch('{}', ?2)) "
            <> ("ON CONFLICT (" <> keyColumn table <> ") DO UPDATE SET doc = CASE ")
            <> "WHEN json_valid(doc) THEN json_patch(doc, json(?2)) "
            <> "ELSE excluded.doc END"
    delete = "DELETE FROM " <> tableName table <> " WHERE " <> keyColumn table <> " = ?1"

-- | What a save of a table's documents writes.
data DocsChange k = DocsChange
    { patches :: Map k Object
    -- ^ By key, a document's members to merge into the one stored, a member to remove as null.
    , deleted :: Set k
    -- ^ The keys of the documents to remove.
    }
    deriving stock (Eq, Show)

-- | What a save of documents writes, going from one state of them to another: each document's members that
-- changed, a removed one as null, but none of those off limits; and the keys of those the later state lacks.
docsChanged
    :: Ord k
    => Map k Object
    -- ^ The documents before.
    -> Map k Object
    -- ^ The documents after.
    -> Map k (Set Text)
    -- ^ By key, the members off limits while the document is among those before.
    -> DocsChange k
docsChanged before after offLimits =
    DocsChange
        { patches = Map.filter (not . KeyMap.null) (Map.mapWithKey patch after)
        , deleted = Map.keysSet before `Set.difference` Map.keysSet after
        }
  where
    patch key doc =
        KeyMap.fromList
            [ (member, now)
            | member <- KeyMap.keys (KeyMap.union was doc)
            , Key.toText member `Set.notMember` locked
            , let now = fromMaybe Null (KeyMap.lookup member doc)
            , now /= fromMaybe Null (KeyMap.lookup member was)
            ]
      where
        was = Map.findWithDefault KeyMap.empty key before
        locked
            | key `Map.member` before = Map.findWithDefault Set.empty key offLimits
            | otherwise = Set.empty

-- | Every row a query gives, each as its columns.
select :: Database -> Text -> IO [[SQLData]]
select db sql =
    bracket (SQLite.prepare db sql) SQLite.finalize rows
  where
    rows statement = do
        result <- SQLite.step statement
        case result of
            Row -> (:) <$> SQLite.columns statement <*> rows statement
            Done -> pure []

-- | Runs a statement that gives no rows with its parameters, leaving it ready to run again.
execute :: Statement -> [SQLData] -> IO ()
execute statement parameters = do
    SQLite.bind statement parameters
    (() <$ SQLite.step statement) `finally` SQLite.reset statement

-- | Runs work in a transaction.
transaction :: Database -> IO () -> IO ()
transaction db work =
    bracketOnError (SQLite.exec db "BEGIN") (\() -> SQLite.exec db "ROLLBACK") $ \() -> do
        work
        SQLite.exec db "COMMIT"
