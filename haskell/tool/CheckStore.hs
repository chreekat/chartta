-- | Says whether the app understands all that is in a store, another build's
-- or the Flutter app's, and would write it back the same. It tells of no place
-- or label. Give it a copy: it adds the tables that the store lacks.
module Main (main) where

import Control.Monad (unless)
import Data.Aeson (Value (..))
import Data.Aeson.Key (toText)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.IO qualified as Text
import System.Directory (doesFileExist)
import System.Environment (getArgs)
import System.Exit (die, exitFailure)

import Chartta.Camera (Camera (..), Place (..))
import Chartta.Documents (Document, pointDocument, pointFrom, routeDocuments, routesFrom)
import Chartta.Look (minBrightness)
import Chartta.Routes (setOut)
import Chartta.Settings (Settings (..), settingsDoc, settingsFrom, startingPage, valueOr)
import Chartta.Store (closeStore, openStore, readPoints, readRoutes, readSettings)

main :: IO ()
main =
    getArgs >>= \case
        [path] -> do
            -- Else it would make one.
            there <- doesFileExist path
            unless there (die (path <> " is not there"))
            store <- openStore (Text.pack path)
            points <- readPoints store
            routes <- readRoutes store
            settings <- readSettings store
            closeStore store
            let read' = settingsFrom settings
                again =
                    settingsDoc
                        (valueOr 0 read'.hue)
                        (valueOr minBrightness read'.brightness)
                        (startingPage read')
                        (valueOr Camera{center = Place{lat = 0, lon = 0}, zoom = 0, bearing = 0} read'.camera)
                        (valueOr "" read'.currentRoute)
                        (valueOr setOut read'.navigation)
            same <-
                and
                    <$> sequence
                        [ told "points" (Text.pack . show) (members <$> points) (maybe Map.empty (pointDocument . fst) . pointFrom <$> points)
                        , told "routes" id (members <$> routes) (routeDocuments (fst (routesFrom routes)))
                        , told "settings" id (Map.singleton "" <$> settings) (Map.singleton "" <$> again)
                        ]
            unless same exitFailure
        _ -> die "check-store <chartta.sqlite>"
    where
        told :: Ord key => Text -> (key -> Text) -> Map key Document -> Map key Document -> IO Bool
        told what name stored written = do
            let differing =
                    [ key
                    | (key, document) <- Map.toList stored
                    , fmap bare (Map.lookup key written) /= Just (bare document)
                    ]
            Text.putStrLn
                ( what
                    <> ": "
                    <> Text.pack (show (Map.size stored))
                    <> ", not the same if written back: "
                    <> Text.unwords (Text.pack (show (length differing)) : map name differing)
                )
            pure (null differing)

-- | Without what is null, which the store leaves out.
bare :: Document -> Document
bare = fmap within . Map.filter (/= Null)
    where
        within = \case
            Object its -> Object (within <$> KeyMap.filter (/= Null) its)
            other -> other

members :: Value -> Document
members = \case
    Object its -> Map.mapKeys toText (KeyMap.toMap its)
    -- No document is like it.
    other -> Map.singleton "" other
