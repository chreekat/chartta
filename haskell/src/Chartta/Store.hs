-- | The app's saved state, in SQLite, readable by every version of the app
-- and kept whole by every version's writes; ARCHITECTURE.md's decision 8 has
-- the rule. A setting's value is JSON.
module Chartta.Store (Store, openStore, closeStore, readSettings, writeSettings) where

import Control.Exception (bracket, bracketOnError, onException)
import Control.Monad (unless, void)
import Data.Aeson (Value, decodeStrictText, encode)
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text.Encoding (decodeUtf8)
import Database.SQLite3 (Database, SQLData (..), StepResult (..))
import Database.SQLite3 qualified as SQLite

type Store = Database

-- | Opens the store at a path, and adds the file and the table it lacks. All
-- else that is in it stays.
openStore :: Text -> IO Store
openStore path = bracketOnError (SQLite.open path) SQLite.close $ \store -> do
    SQLite.exec store "CREATE TABLE IF NOT EXISTS setting (key TEXT PRIMARY KEY, value TEXT NOT NULL)"
    pure store

closeStore :: Store -> IO ()
closeStore = SQLite.close

-- | Every setting by its key, but for those that are not JSON.
readSettings :: Store -> IO (Map Text Value)
readSettings store = bracket (SQLite.prepare store "SELECT key, value FROM setting") SQLite.finalize (go Map.empty)
    where
        go found statement =
            SQLite.step statement >>= \case
                Done -> pure found
                Row ->
                    SQLite.columns statement >>= \case
                        [SQLText key, SQLText text]
                            | Just value <- decodeStrictText text -> go (Map.insert key value found) statement
                        _ -> go found statement

-- | Saves settings, all or none, each merged into what is there as a JSON
-- merge patch: an object keeps the members that this build doesn't write and
-- loses those set to null, and any other value takes the place of the old.
writeSettings :: Store -> Map Text Value -> IO ()
writeSettings store settings = unless (Map.null settings) $ do
    SQLite.exec store "BEGIN"
    write `onException` SQLite.exec store "ROLLBACK"
    where
        write = do
            bracket (SQLite.prepare store upsert) SQLite.finalize $ \statement ->
                for_ (Map.toList settings) $ \(key, value) -> do
                    SQLite.reset statement
                    SQLite.bind statement [SQLText key, SQLText (decodeUtf8 (Lazy.toStrict (encode value)))]
                    void (SQLite.step statement)
            SQLite.exec store "COMMIT"
        upsert =
            "INSERT INTO setting (key, value) VALUES (?1, json_patch('{}', ?2)) \
            \ON CONFLICT (key) DO UPDATE SET value = CASE \
            \WHEN json_valid(value) THEN json_patch(value, json(?2)) \
            \ELSE excluded.value END"
