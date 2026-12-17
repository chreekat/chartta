module Chartta.Store.StoreTest (tests) where

import Chartta.Store.Store
import Control.Exception (bracket)
import Data.Aeson (Object, Value (..), toJSON)
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as ByteString
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text.Encoding (decodeUtf8)
import Database.SQLite3 (Database, SQLData (..))
import Database.SQLite3 qualified as SQLite
import System.IO.Temp (withSystemTempDirectory)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, testCase, (@?=))
import Test.Tasty.QuickCheck
    ( Gen
    , chooseInt
    , elements
    , forAllShrink
    , ioProperty
    , listOf
    , shrinkList
    , sublistOf
    , testProperty
    , (===)
    )

-- | Runs an action on a store of its own, in memory, without any table.
withEmpty :: (Database -> IO a) -> IO a
withEmpty = bracket (SQLite.open ":memory:") SQLite.close

-- | Runs an action on a store of its own, in memory, with this build's tables.
withFresh :: (Database -> IO a) -> IO a
withFresh action = withEmpty $ \db -> bootstrap db >> action db

object :: [(Key, Value)] -> Object
object = KeyMap.fromList

array :: [Value] -> Value
array = toJSON

-- | Runs an action on a store from the corpus, as this build opens it.
withCorpus :: FilePath -> (Database -> Assertion) -> Assertion
withCorpus name action = withEmpty $ \db -> do
    sql <- ByteString.readFile ("../app/test/store/corpus/" <> name)
    SQLite.exec db (decodeUtf8 sql)
    bootstrap db
    action db

-- | Documents with a core member each and some others, none null, under a few small keys.
genDocs :: Gen (Map Int Object)
genDocs = Map.fromList <$> listOf ((,) <$> chooseInt (1, 5) <*> genDoc)
  where
    genDoc = do
        lat <- genMember
        others <- sublistOf ["label", "type", "points"]
        values <- traverse (const genMember) others
        pure (object (("lat", lat) : zip others values))
    genMember = elements [Number 68, Number 68.5, String "LUNCH", Bool True, array [Number 1, Number 2]]

-- | Fewer documents, and documents with fewer of the members beside the core.
shrinkDocs :: Map Int Object -> [Map Int Object]
shrinkDocs docs =
    Map.fromList <$> shrinkList shrinkDoc (Map.toList docs)
  where
    shrinkDoc (key, doc) = [(key, KeyMap.delete member doc) | member <- KeyMap.keys doc, member /= "lat"]

tests :: TestTree
tests =
    testGroup
        "Store.Store"
        [ testCase "a setting saved is there when the store is opened again" $
            withSystemTempDirectory "chartta_store" $ \dir -> do
                let path = dir <> "/chartta.sqlite"
                absent <- bracket (openStore path) SQLite.close $ \first -> do
                    before <- readSettings first
                    writeSettings first (object [("hue", Number 200)])
                    pure before
                absent @?= object []
                saved <- bracket (openStore path) SQLite.close readSettings
                saved @?= object [("hue", Number 200)]
        , testCase "a save keeps what this build does not write: other keys, and an object's other members" $
            withFresh $ \db -> do
                SQLite.exec db "INSERT INTO setting VALUES ('later', '1'), ('camera', '{\"zoom\": 9, \"tilt\": 30}')"
                writeSettings db (object [("hue", Number 50), ("camera", Object (object [("zoom", Number 12)]))])
                settings <- readSettings db
                settings
                    @?= object
                        [ ("later", Number 1)
                        , ("camera", Object (object [("zoom", Number 12), ("tilt", Number 30)]))
                        , ("hue", Number 50)
                        ]
        , testCase "a value that is not JSON is skipped on reading and replaced on saving" $
            withFresh $ \db -> do
                SQLite.exec db "INSERT INTO setting VALUES ('hue', 'green')"
                skipped <- readSettings db
                skipped @?= object []
                writeSettings db (object [("hue", Number 10)])
                replaced <- readSettings db
                replaced @?= object [("hue", Number 10)]
        , testCase "opening keeps tables and rows this build does not know" $
            withEmpty $ \db -> do
                SQLite.exec db "CREATE TABLE later (x)"
                SQLite.exec db "INSERT INTO later VALUES ('kept')"
                bootstrap db
                rows <- bracket (SQLite.prepare db "SELECT x FROM later") SQLite.finalize $ \statement -> do
                    _ <- SQLite.step statement
                    SQLite.columns statement
                rows @?= [SQLText "kept"]
        , testProperty "saving what changed between two states of the documents turns the first, stored, into it" $
            forAllShrink genDocs shrinkDocs $ \before ->
                forAllShrink genDocs shrinkDocs $ \after ->
                    ioProperty . withFresh $ \db -> do
                        writeDocs db WaypointTable before Set.empty
                        let change = docsChanged before after Map.empty
                        writeDocs db WaypointTable change.patches change.deleted
                        stored <- readDocs db WaypointTable
                        pure (stored === after)
        , testGroup
            "every store in the corpus reads with this build"
            [ testCase "001-hue.sql" $
                withCorpus "001-hue.sql" $ \db -> do
                    settings <- readSettings db
                    settings @?= object [("hue", Number 200)]
            , testCase "002-settings.sql" $
                withCorpus "002-settings.sql" $ \db -> do
                    settings <- readSettings db
                    settings
                        @?= object
                            [ ("hue", Number 200)
                            , ("brightness", Number 0.5)
                            , ("orientation", String "free")
                            , ("centering", String "following")
                            , ("presentPosition", String "shown")
                            , ("waypointData", String "shown")
                            , ("bezel", String "hidden")
                            , ("grid", String "hidden")
                            , ("inactiveRoutes", String "hidden")
                            ,
                                ( "camera"
                                , Object . object $
                                    [ ("lat", Number 68)
                                    , ("lon", Number 24.1)
                                    , ("zoom", Number 12.5)
                                    , ("bearing", Number 30)
                                    ]
                                )
                            ]
            , testCase "003-nav.sql" $
                withCorpus "003-nav.sql" $ \db -> do
                    settings <- readSettings db
                    settings
                        @?= object
                            [ ("hue", Number 200)
                            , ("currentRoute", String "B")
                            ,
                                ( "navigation"
                                , Object . object $
                                    [ ("leg", Number 1)
                                    , ("direct", Null)
                                    , ("origin", Object (object [("lat", Number 68), ("lon", Number 24)]))
                                    ]
                                )
                            ]
                    waypoints <- readDocs db WaypointTable
                    waypoints
                        @?= Map.fromList
                            [ (1, object [("lat", Number 68), ("lon", Number 24.1), ("type", String "start")])
                            ,
                                ( 2
                                , object
                                    [ ("lat", Number 68.05)
                                    , ("lon", Number 24.15)
                                    , ("label", String "LUNCH")
                                    , ("type", String "rest")
                                    ]
                                )
                            , (4, object [("lat", Number 68.1), ("lon", Number 24.2), ("type", String "night")])
                            ]
                    routes <- readDocs db RouteTable
                    routes
                        @?= Map.fromList
                            [ ("A" :: Text, object [("points", array [])])
                            , ("B", object [("points", array [Number 1, Number 2, Number 4])])
                            ]
            ]
        ]
