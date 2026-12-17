module Chartta.Store.NavTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Points.Waypoint (PointType (..), Waypoint (..), nameWaypoint, retypeWaypoint)
import Chartta.Routes.Route (Routes (..), initialRoutes, withCurrent, withSequence)
import Chartta.Store.Nav
import Chartta.Store.Store
import Control.Exception (bracket)
import Data.Aeson (Object, Value (..), toJSON)
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Set qualified as Set
import Database.SQLite3 (Database, SQLData (..))
import Database.SQLite3 qualified as SQLite
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck
    ( Gen
    , arbitraryBoundedEnum
    , choose
    , chooseInt
    , elements
    , forAllShrink
    , shrink
    , testProperty
    , (===)
    )

here :: Place
here = Place{lat = 68, lon = 24.1}

-- | A plain, unnamed waypoint.
plain :: Int -> Place -> Waypoint
plain index position = Waypoint{index, position, label = Nothing, pointType = PlainWaypoint}

-- | Runs an action on a store of its own, in memory, with this build's tables.
withFresh :: (Database -> IO a) -> IO a
withFresh action = bracket (SQLite.open ":memory:") SQLite.close $ \db -> bootstrap db >> action db

object :: [(Key, Value)] -> Object
object = KeyMap.fromList

array :: [Value] -> Value
array = toJSON

-- | A waypoint anywhere on the Earth, of any type, named or not.
genWaypoint :: Gen Waypoint
genWaypoint = do
    index <- chooseInt (1, 9999)
    lat <- choose (-90, 90)
    lon <- choose (-180, 180)
    label <- elements [Nothing, Just "LUNCH", Just "LAAVU 2"]
    pointType <- arbitraryBoundedEnum
    pure Waypoint{index, position = Place{lat, lon}, label, pointType}

-- | The waypoint unnamed, plain, numbered lower, or nearer where the equator meets the prime meridian.
shrinkWaypoint :: Waypoint -> [Waypoint]
shrinkWaypoint w =
    [w{label = Nothing} | Just _ <- [w.label]]
        <> [w{pointType = PlainWaypoint} | w.pointType /= PlainWaypoint]
        <> [w{index} | index <- shrink w.index, index >= 1]
        <> [w{position = Place{lat, lon = w.position.lon}} | lat <- shrink w.position.lat]
        <> [w{position = Place{lat = w.position.lat, lon}} | lon <- shrink w.position.lon]

tests :: TestTree
tests =
    testGroup
        "Store.Nav"
        [ testCase "a waypoint saved is the one read back" $ do
            let lunch = Waypoint{index = 3, position = here, label = Just "LUNCH", pointType = Rest}
            waypointFrom 3 (waypointDoc lunch) @?= Just ReadWaypoint{waypoint = lunch, notUnderstood = Set.empty}
            KeyMap.lookup "label" (waypointDoc (plain 1 here)) @?= Just Null
        , testCase
            ( "a type or label this build does not understand leaves the waypoint "
                <> "plain or unnamed, and is named as not understood"
            )
            $ waypointFrom
                2
                ( object
                    [ ("lat", Number 68)
                    , ("lon", Number 24.1)
                    , ("type", String "shelter")
                    , ("label", Object (object [("fi", String "LAAVU")]))
                    , ("later", Bool True)
                    ]
                )
                @?= Just ReadWaypoint{waypoint = plain 2 here, notUnderstood = Set.fromList ["type", "label"]}
        , testCase "a waypoint whose position does not read is damaged, and left out" $ do
            waypointFrom 1 (object [("lat", String "north"), ("lon", Number 24)]) @?= Nothing
            waypointFrom 1 (object [("lon", Number 24)]) @?= Nothing
        , testCase "routes saved are the ones read back; a route whose points do not read is empty" $ do
            let routes = withCurrent (withSequence initialRoutes 1 [3, 1, 2]) 1
                read' = routesFrom (routeDocs routes) 1
            read'.sequences @?= routes.sequences
            read'.current @?= 1
            routeFrom (object [("points", array [Number 1, String "two"])]) @?= []
        , testProperty "any waypoint saved is the one read back, all of it understood" $
            forAllShrink genWaypoint shrinkWaypoint $ \waypoint ->
                waypointFrom waypoint.index (waypointDoc waypoint)
                    === Just ReadWaypoint{waypoint, notUnderstood = Set.empty}
        , testGroup
            "a save of documents"
            [ testCase "patches only the members that changed, a removed one as null, and deletes those gone" $ do
                let change =
                        docsChanged
                            ( Map.fromList
                                [ (1 :: Int, object [("lat", Number 68), ("label", String "A")])
                                , (2, object [("lat", Number 69)])
                                ]
                            )
                            ( Map.fromList
                                [ (1, object [("lat", Number 68), ("label", Null)])
                                , (3, object [("lat", Number 70)])
                                ]
                            )
                            Map.empty
                change.patches @?= Map.fromList [(1, object [("label", Null)]), (3, object [("lat", Number 70)])]
                change.deleted @?= Set.fromList [2]
            , testCase "never writes a member not understood, unless the document is new" $ do
                let change =
                        docsChanged
                            (Map.fromList [(1 :: Int, object [("type", String "waypoint"), ("label", String "A")])])
                            ( Map.fromList
                                [ (1, object [("type", String "parking"), ("label", String "B")])
                                , (2, object [("type", String "parking")])
                                ]
                            )
                            (Map.fromList [(1, Set.fromList ["type"]), (2, Set.fromList ["type"])])
                change.patches
                    @?= Map.fromList [(1, object [("label", String "B")]), (2, object [("type", String "parking")])]
            , testCase "keeps the members this build does not write, and removes those it sets null" $
                withFresh $ \db -> do
                    SQLite.exec
                        db
                        ( "INSERT INTO waypoint VALUES (1, "
                            <> "'{\"lat\": 68, \"lon\": 24, \"label\": \"A\", \"later\": [1]}')"
                        )
                    writeDocs
                        db
                        WaypointTable
                        ( Map.fromList
                            [ (1, object [("label", Null), ("lat", Number 69)])
                            , (2, object [("lat", Number 70), ("lon", Number 25), ("label", Null)])
                            ]
                        )
                        Set.empty
                    patched <- readDocs db WaypointTable
                    patched
                        @?= Map.fromList
                            [ (1, object [("lat", Number 69), ("lon", Number 24), ("later", array [Number 1])])
                            , (2, object [("lat", Number 70), ("lon", Number 25)])
                            ]
                    writeDocs db WaypointTable Map.empty (Set.fromList [1])
                    left <- readDocs db WaypointTable
                    Map.keys left @?= [2]
            ]
        , testCase "a newer build's store survives this build reading it and saving its edits" $
            withFresh $ \db -> do
                -- As a newer build might write it: a point type, a member, a setting value and a table this build
                -- does not know.
                SQLite.exec db "CREATE TABLE track (id INTEGER PRIMARY KEY, doc TEXT NOT NULL)"
                SQLite.exec db "INSERT INTO track VALUES (1, '{\"fixes\": []}')"
                SQLite.exec db $
                    "INSERT INTO waypoint VALUES "
                        <> "(1, '{\"lat\":68,\"lon\":24,\"type\":\"shelter\",\"label\":\"LAAVU\",\"ele\":312}'), "
                        <> "(2, '{\"lat\":68.1,\"lon\":24.1,\"type\":\"waypoint\",\"ele\":290}')"
                SQLite.exec db "INSERT INTO setting VALUES ('orientation', '\"track-up\"')"
                stored <- readDocs db WaypointTable
                let read' = mapMaybe (uncurry waypointFrom) (Map.toList stored)
                Map.keys stored @?= map (.waypoint.index) read'
                -- What this build saves: point 2 renamed, a new point 3, and point 1, drawn plain, retyped. The
                -- app keeps the retyping off limits; the save holds even if it were not.
                let named = nameWaypoint (map (.waypoint) read') 2 "lunch"
                    waypoints = retypeWaypoint named 1 Parking <> [plain 3 here]
                    change =
                        docsChanged
                            (Map.fromList [(r.waypoint.index, waypointDoc r.waypoint) | r <- read'])
                            (Map.fromList [(w.index, waypointDoc w) | w <- waypoints])
                            ( Map.fromList
                                [(r.waypoint.index, r.notUnderstood) | r <- read', not (Set.null r.notUnderstood)]
                            )
                writeDocs db WaypointTable change.patches change.deleted
                writeSettings db (object [("hue", Number 10)])
                docs <- readDocs db WaypointTable
                Map.lookup 1 docs
                    @?= Just
                        ( object
                            [ ("lat", Number 68)
                            , ("lon", Number 24)
                            , ("type", String "shelter")
                            , ("label", String "LAAVU")
                            , ("ele", Number 312)
                            ]
                        )
                Map.lookup 2 docs
                    @?= Just
                        ( object
                            [ ("lat", Number 68.1)
                            , ("lon", Number 24.1)
                            , ("type", String "waypoint")
                            , ("ele", Number 290)
                            , ("label", String "LUNCH")
                            ]
                        )
                Map.lookup 3 docs @?= Just (KeyMap.delete "label" (waypointDoc (plain 3 here)))
                settings <- readSettings db
                KeyMap.lookup "orientation" settings @?= Just (String "track-up")
                tracks <- bracket (SQLite.prepare db "SELECT doc FROM track") SQLite.finalize $ \statement -> do
                    _ <- SQLite.step statement
                    SQLite.columns statement
                tracks @?= [SQLText "{\"fixes\": []}"]
        ]
