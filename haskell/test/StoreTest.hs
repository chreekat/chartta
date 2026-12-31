module StoreTest (tests) where

import Control.Exception (bracket)
import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Foldable (for_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.IO qualified as Text
import Database.SQLite3 qualified as SQLite
import System.Directory (getTemporaryDirectory, listDirectory, removeFile)
import System.FilePath (takeExtension)
import System.IO (hClose, openTempFile)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

import Chartta.Camera (Camera (..), Place (..))
import Chartta.Documents (Changes (..), Edits (..), pointFrom, routesFrom, unchanged)
import Chartta.Mode
import Chartta.Points (PointType (..), Waypoint (..))
import Chartta.Routes (Navigation (..), noRoutes, setOut)
import Chartta.Routes qualified as Routes
import Chartta.Settings hiding (Settings (..))
import Chartta.Settings qualified as Settings
import Chartta.Store

-- | A store that the test may first have filled with SQL.
withStore :: Text -> (Store -> IO a) -> IO a
withStore sql act = withFile' $ \path -> do
    bracket (SQLite.open path) SQLite.close (`SQLite.exec` sql)
    bracket (openStore path) closeStore act

withFile' :: (Text -> IO a) -> IO a
withFile' = bracket create (removeFile . Text.unpack)
    where
        create = do
            (path, handle) <- (`openTempFile` "chartta.sqlite") =<< getTemporaryDirectory
            Text.pack path <$ hClose handle

writeSettings' :: Store -> Map Text Value -> IO ()
writeSettings' store settings = write store Changes{settings, points = unchanged, routes = unchanged}

table :: Text
table = "CREATE TABLE setting (key TEXT PRIMARY KEY, value TEXT NOT NULL);"

number :: Double -> Value
number = toJSON

tests :: TestTree
tests =
    testGroup
        "Store"
        [ testCase "a setting saved is there when the store is opened again" $ withFile' $ \path -> do
            bracket (openStore path) closeStore $ \store -> do
                read' <- settingsFrom <$> readSettings store
                read'.hue @?= Absent
                writeSettings' store (Map.singleton "hue" (number 200))
            bracket (openStore path) closeStore $ \store -> do
                read' <- settingsFrom <$> readSettings store
                read'.hue @?= Known 200
        , testCase "a save keeps what this build doesn't write: other keys, and an object's other members" $
            withStore (table <> "INSERT INTO setting VALUES ('later', '1'), ('camera', '{\"zoom\": 9, \"tilt\": 30}')") $ \store -> do
                writeSettings' store (Map.fromList [("hue", number 50), ("camera", object ["zoom" .= number 12])])
                readSettings store
                    >>= (@?= Map.fromList [("later", number 1), ("camera", object ["zoom" .= number 12, "tilt" .= number 30]), ("hue", number 50)])
        , testCase "a value that is not JSON is skipped on reading and replaced on saving" $
            withStore (table <> "INSERT INTO setting VALUES ('hue', 'green')") $ \store -> do
                readSettings store >>= (@?= Map.empty)
                writeSettings' store (Map.singleton "hue" (number 10))
                readSettings store >>= (@?= Map.singleton "hue" (number 10))
        , testCase "opening keeps tables and rows this build doesn't know" $
            withStore "CREATE TABLE later (x); INSERT INTO later VALUES ('kept')" $ \store ->
                bracket (SQLite.prepare store "SELECT x FROM later") SQLite.finalize $ \statement -> do
                    _ <- SQLite.step statement
                    SQLite.columns statement >>= (@?= [SQLite.SQLText "kept"])
        , testCase "a setting is absent, understood, or not understood" $ do
            let hue value = (settingsFrom (Map.singleton "hue" value)).hue
            (settingsFrom (Map.singleton "later" (number 1))).hue @?= Absent
            hue (number 200) @?= Known 200
            map hue [String "green", number 400, Null] @?= [NotUnderstood, NotUnderstood, NotUnderstood]
        , testCase "a save writes only what changed, and never a setting not understood" $ do
            let doc hue = settingsDoc hue 0.7 mapPage camera "A" setOut
                asRead = settingsFrom . maybe Map.empty (Map.singleton "hue")
            settingsChanged (asRead Nothing) (doc 120) (doc 130) @?= Map.singleton "hue" (number 130)
            settingsChanged (asRead (Just (number 120))) (doc 120) (doc 120) @?= Map.empty
            settingsChanged (asRead (Just (String "green"))) (doc 120) (doc 130) @?= Map.empty
        , testCase "the options, brightness and camera saved are the ones read back, on the main page" $
            withStore "" $ \store -> do
                let page = mapPage{orientation = Free, centering = OnPosition, position = Shown, ahead = Shown, subPage = ShowSubPage, frame = Hidden, grid = Hidden}
                writeSettings' store (settingsDoc 10 0.5 page camera "A" setOut)
                read' <- settingsFrom <$> readSettings store
                startingPage read' @?= page{subPage = NoSubPage}
                read'.brightness @?= Known 0.5
                read'.camera @?= Known camera
                startingPage (settingsFrom Map.empty) @?= mapPage
        , testCase "a camera lacking its bearing faces north; one this build can't read is not understood" $ do
            let read' members = (settingsFrom (Map.singleton "camera" (object members))).camera
            read' ["lat" .= number 68, "lon" .= number 24.1, "zoom" .= number 12.5] @?= Known camera{bearing = 0}
            read' ["lat" .= number 68, "lon" .= number 24] @?= NotUnderstood
            read' ["lat" .= String "north", "lon" .= number 24, "zoom" .= number 10] @?= NotUnderstood
            read' ["lat" .= number 68, "lon" .= number 24, "zoom" .= number 10, "bearing" .= String "up"] @?= NotUnderstood
        , testCase "an option or brightness not understood puts its key off limits and keeps its default" $ do
            let read' = settingsFrom (Map.fromList [("orientation", String "track-up"), ("brightness", number 7), ("grid", String "hidden")])
            offLimitsOf read' @?= Set.fromList [ToggleNorthUp, Open BrightnessMenu]
            startingPage read' @?= mapPage{grid = Hidden}
        , testCase "every store in the corpus reads with this build" $ do
            let corpus name = do
                    sql <- Text.readFile ("../app/test/store/corpus/" <> name)
                    withStore sql (fmap settingsFrom . readSettings)
            names <- filter ((== ".sql") . takeExtension) <$> listDirectory "../app/test/store/corpus"
            for_ names $ \name -> do
                read' <- corpus name
                (name, offLimitsOf read', read'.camera == NotUnderstood) @?= (name, Set.empty, False)
            hue <- corpus "001-hue.sql"
            hue.hue @?= Known 200
            startingPage hue @?= mapPage
            settings <- corpus "002-settings.sql"
            settings.brightness @?= Known 0.5
            startingPage settings @?= mapPage{orientation = Free, centering = OnPosition, position = Shown, ahead = Shown, frame = Hidden, grid = Hidden}
            settings.camera @?= Known camera
            nav <- corpus "003-nav.sql"
            nav.hue @?= Known 200
            (nav.currentRoute, nav.navigation) @?= (Known "B", Known setOut{leg = 1, origin = Just Place{lat = 68, lon = 24}})
            routes <- (`withStore` readRoutes) =<< Text.readFile "../app/test/store/corpus/003-nav.sql"
            routesFrom routes @?= (noRoutes{Routes.sequences = Map.insert "B" [1, 2, 4] noRoutes.sequences}, Set.empty)
            points <- (`withStore` readPoints) =<< Text.readFile "../app/test/store/corpus/003-nav.sql"
            fmap pointFrom points
                @?= Map.fromList
                    [ (index, Just (Waypoint{place = Place{lat, lon}, label, kind}, Set.empty))
                    | (index, lat, lon, label, kind) <-
                        [(1, 68, 24.1, Nothing, Start), (2, 68.05, 24.15, Just "LUNCH", Break), (4, 68.1, 24.2, Nothing, NightStop)]
                    ]
        , testCase "a save of points merges what changed, takes out what is null, and deletes" $
            withStore "" $ \store -> do
                let save edits = write store Changes{settings = Map.empty, points = edits, routes = unchanged}
                save Edits{patches = Map.fromList [(1, Map.fromList [("lat", number 68), ("label", String "A"), ("later", number 1)]), (2, Map.empty)], deleted = Set.empty}
                save Edits{patches = Map.fromList [(1, Map.fromList [("lat", number 69), ("label", Null)])], deleted = Set.fromList [2]}
                readPoints store >>= (@?= Map.singleton 1 (object ["lat" .= number 69, "later" .= number 1]))
        , testCase "navigation without a place or a direct route has none; one that can't be read is left alone" $ do
            let read' members = (settingsFrom (Map.singleton "navigation" (object members))).navigation
            read' ["leg" .= number 2] @?= Known setOut{leg = 2}
            read' ["leg" .= number 2, "direct" .= number 7, "origin" .= Null] @?= Known setOut{leg = 2, direct = Just 7}
            map read' [["leg" .= number (-1)], ["leg" .= number 1, "direct" .= String "home"], ["leg" .= number 1, "origin" .= number 3], []]
                @?= replicate 4 NotUnderstood
            (settingsFrom (Map.singleton "currentRoute" (String "Z"))).currentRoute @?= NotUnderstood
        , testCase "a save leaves a newer build's store as it was" $
            withStore (table <> "CREATE TABLE waypoint (id INTEGER PRIMARY KEY, doc TEXT NOT NULL); INSERT INTO waypoint VALUES (1, '{\"later\":1}'); INSERT INTO setting VALUES ('orientation', '\"track-up\"'), ('hue', '1')") $ \store -> do
                asRead <- settingsFrom <$> readSettings store
                writeSettings' store (settingsChanged asRead Map.empty (settingsDoc 10 0.5 mapPage camera "A" setOut))
                saved <- readSettings store :: IO (Map Text Value)
                Map.lookup "orientation" saved @?= Just (String "track-up")
                Map.lookup "hue" saved @?= Just (number 10)
        ]
    where
        camera = Camera{center = Place{lat = 68, lon = 24.1}, zoom = 12.5, bearing = 30}
