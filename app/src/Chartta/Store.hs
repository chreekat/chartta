-- | The app's saved state, in SQLite, readable by every version of the app
-- and kept whole by every version's writes; ARCHITECTURE.md's decision 8 has
-- the rule. All values are JSON.
module Chartta.Store (Store, openStore, closeStore, readSettings, readPoints, readRoutes, write) where

import Control.Exception (bracket, bracketOnError, onException)
import Control.Monad (void)
import Data.Aeson (ToJSON, Value, decodeStrictText, encode)
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8)
import Database.SQLite3 (Database, SQLData (..), StepResult (..))
import Database.SQLite3 qualified as SQLite

import Chartta.Documents (Changes (..), Edits (..))

type Store = Database

-- | A table of JSON values under keys.
data Table key = Table
    { name, keyColumn, keyType, valueColumn :: Text
    , toKey :: key -> SQLData
    , fromKey :: SQLData -> Maybe key
    }

settingTable :: Table Text
settingTable =
    Table
        { name = "setting"
        , keyColumn = "key"
        , keyType = "TEXT"
        , valueColumn = "value"
        , toKey = SQLText
        , fromKey = \case SQLText key -> Just key; _ -> Nothing
        }

pointTable :: Table Int
pointTable =
    Table
        { name = "waypoint"
        , keyColumn = "id"
        , keyType = "INTEGER"
        , valueColumn = "doc"
        , toKey = SQLInteger . fromIntegral
        , fromKey = \case SQLInteger key -> Just (fromIntegral key); _ -> Nothing
        }

routeTable :: Table Text
routeTable = settingTable{name = "route", keyColumn = "name", valueColumn = "doc"}

-- | Opens the store at a path, and adds the file and the tables it lacks. All
-- else that is in it stays.
openStore :: Text -> IO Store
openStore path = bracketOnError (SQLite.open path) SQLite.close $ \store -> do
    create store settingTable
    create store pointTable
    create store routeTable
    pure store
    where
        create :: Store -> Table key -> IO ()
        create store table =
            SQLite.exec store . Text.unwords $
                ["CREATE TABLE IF NOT EXISTS", table.name]
                    <> ["(", table.keyColumn, table.keyType, "PRIMARY KEY,", table.valueColumn, "TEXT NOT NULL )"]

closeStore :: Store -> IO ()
closeStore = SQLite.close

-- | Every setting by its key, but for those that are not JSON.
readSettings :: Store -> IO (Map Text Value)
readSettings store = readTable store settingTable

-- | Every point's document by its number, but for those that are not JSON.
readPoints :: Store -> IO (Map Int Value)
readPoints store = readTable store pointTable

-- | Every route's document by its name, but for those that are not JSON.
readRoutes :: Store -> IO (Map Text Value)
readRoutes store = readTable store routeTable

readTable :: Ord key => Store -> Table key -> IO (Map key Value)
readTable store table = bracket (SQLite.prepare store select) SQLite.finalize (go Map.empty)
    where
        select = Text.unwords ["SELECT", table.keyColumn, ",", table.valueColumn, "FROM", table.name]
        go found statement =
            SQLite.step statement >>= \case
                Done -> pure found
                Row ->
                    SQLite.columns statement >>= \case
                        [key, SQLText text]
                            | Just key' <- table.fromKey key
                            , Just value <- decodeStrictText text ->
                                go (Map.insert key' value found) statement
                        _ -> go found statement

-- | Saves changes, all or none, each value merged into what is there as a JSON
-- merge patch: an object keeps the members that this build doesn't write and
-- loses those set to null, and any other value takes the place of the old.
write :: Store -> Changes -> IO ()
write store changes = do
    SQLite.exec store "BEGIN"
    act `onException` SQLite.exec store "ROLLBACK"
    where
        act = do
            merge settingTable changes.settings
            edit pointTable changes.points
            edit routeTable changes.routes
            SQLite.exec store "COMMIT"

        edit :: Table key -> Edits key -> IO ()
        edit table edits = merge table edits.patches >> delete table edits.deleted

        merge :: ToJSON value => Table key -> Map key value -> IO ()
        merge table values = forEach (upsert table) $ \run ->
            for_ (Map.toList values) $ \(key, value) ->
                run [table.toKey key, SQLText (decodeUtf8 (Lazy.toStrict (encode value)))]

        delete :: Table key -> Set key -> IO ()
        delete table keys =
            forEach (Text.unwords ["DELETE FROM", table.name, "WHERE", table.keyColumn, "= ?1"]) $ \run ->
                for_ (Set.toList keys) $ \key -> run [table.toKey key]

        forEach sql use = bracket (SQLite.prepare store sql) SQLite.finalize $ \statement ->
            use $ \values -> do
                SQLite.reset statement
                SQLite.bind statement values
                void (SQLite.step statement)

        upsert :: Table key -> Text
        upsert table =
            Text.unwords $
                ["INSERT INTO", table.name, "(", table.keyColumn, ",", value, ") VALUES (?1, json_patch('{}', ?2))"]
                    <> ["ON CONFLICT (", table.keyColumn, ") DO UPDATE SET", value, "= CASE"]
                    <> ["WHEN json_valid(", value, ") THEN json_patch(", value, ", json(?2))"]
                    <> ["ELSE excluded." <> value, "END"]
            where
                value = table.valueColumn
