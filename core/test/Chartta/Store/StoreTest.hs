module Chartta.Store.StoreTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Modes.Mode
    ( Action (..)
    , Bezel (..)
    , Centering (..)
    , Grid (..)
    , MapOrientation (..)
    , MapPage (..)
    , OpenMenu (..)
    , PresentPosition (..)
    , SubPage (..)
    , WaypointData (..)
    , initialMapPage
    )
import Chartta.Routes.Navigation (Navigation (..), initialNavigation)
import Chartta.Store.Settings
import Chartta.Store.Store
import Control.Exception (bracket)
import Data.Aeson (Object, Value (..), toJSON)
import Data.Aeson.Key (Key)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as ByteString
import Data.Foldable (for_)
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
    , choose
    , chooseInt
    , elements
    , forAllShrink
    , ioProperty
    , listOf
    , oneof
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

-- | The map page with every option away from its default, on the main page.
optionsPage :: MapPage
optionsPage =
    MapPage
        { orientation = FreeOrientation
        , centering = Following
        , subPage = NoSubPage
        , menu = NoMenu
        , presentPosition = PresentPositionShown
        , waypointData = WaypointDataShown
        , bezel = BezelHidden
        , grid = GridHidden
        }

-- | What the app saves as settings.
type Saved = (Double, Double, MapPage, Maybe Camera, Int, Navigation)

-- | What a fresh install saves, without a camera yet.
freshSaved :: Saved
freshSaved = (120, 0.7, initialMapPage, Nothing, 0, initialNavigation)

-- | Settings to save, each within what this build reads.
genSaved :: Gen Saved
genSaved =
    (,,,,,)
        <$> choose (0, 359.9)
        <*> choose (0.2, 1)
        <*> genPage
        <*> oneof [pure Nothing, Just <$> (Camera <$> genPlace <*> choose (0, 25) <*> choose (0, 359.9))]
        <*> chooseInt (0, 11)
        <*> ( Navigation
                <$> chooseInt (0, 20)
                <*> oneof [pure Nothing, Just <$> chooseInt (1, 99)]
                <*> oneof [pure Nothing, Just <$> genPlace]
            )
  where
    genPlace = Place <$> choose (-90, 90) <*> choose (-180, 180)
    genPage = do
        orientation <- elements [minBound ..]
        centering <- elements [minBound ..]
        presentPosition <- elements [minBound ..]
        waypointData <- elements [minBound ..]
        bezel <- elements [minBound ..]
        grid <- elements [minBound ..]
        pure
            MapPage
                { orientation
                , centering
                , subPage = NoSubPage
                , menu = NoMenu
                , presentPosition
                , waypointData
                , bezel
                , grid
                }

-- | Settings with one of them as a fresh install has it.
shrinkSaved :: Saved -> [Saved]
shrinkSaved saved@(hue, brightness, page, camera, route, navigation) =
    filter
        (/= saved)
        [ (freshHue, brightness, page, camera, route, navigation)
        , (hue, freshBrightness, page, camera, route, navigation)
        , (hue, brightness, freshPage, camera, route, navigation)
        , (hue, brightness, page, freshCamera, route, navigation)
        , (hue, brightness, page, camera, freshRoute, navigation)
        , (hue, brightness, page, camera, route, freshNavigation)
        ]
  where
    (freshHue, freshBrightness, freshPage, freshCamera, freshRoute, freshNavigation) = freshSaved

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
                (settingsFrom absent).hue @?= Absent
                saved <- bracket (openStore path) SQLite.close readSettings
                saved @?= object [("hue", Number 200)]
                (settingsFrom saved).hue @?= Known 200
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
        , testCase "a setting is absent, understood, or not understood, and unknown ones are ignored" $ do
            (settingsFrom (object [("later", Number 1)])).hue @?= Absent
            (settingsFrom (object [("hue", Number 200)])).hue @?= Known 200
            for_ [String "green", Number 400, Null] $ \value ->
                (settingsFrom (object [("hue", value)])).hue @?= NotUnderstood
        , testCase "a save writes only what changed, and never a setting not understood" $ do
            let doc hue = settingsDoc hue 0.7 initialMapPage Nothing 0 initialNavigation
            settingsChanged (settingsFrom (object [])) (doc 120) (doc 130) @?= object [("hue", Number 130)]
            settingsChanged (settingsFrom (object [("hue", Number 120)])) (doc 120) (doc 120) @?= object []
            settingsChanged (settingsFrom (object [("hue", String "green")])) (doc 120) (doc 130) @?= object []
        , testCase
            ( "the options, brightness and camera saved are the ones read back, and the app opens on the main page "
                <> "with them"
            )
            $ withFresh
            $ \db -> do
                let camera = Camera{center = Place{lat = 68, lon = 24.1}, zoom = 12.5, bearing = 30}
                    shown = optionsPage{subPage = ShowSubPage}
                writeSettings db (settingsDoc 10 0.5 shown (Just camera) 0 initialNavigation)
                settings <- settingsFrom <$> readSettings db
                startingMap settings @?= optionsPage
                settings.brightness @?= Known 0.5
                settings.camera @?= Known camera
                startingMap (settingsFrom (object [])) @?= initialMapPage
        , testCase "the current route and navigation saved are the ones read back; ones not understood are not" $
            withFresh $ \db -> do
                let navigation = Navigation{leg = 2, direct = Just 5, origin = Just Place{lat = 68, lon = 24}}
                    doc = settingsDoc 1 0.7 initialMapPage Nothing 3
                writeSettings db (doc navigation)
                settings <- settingsFrom <$> readSettings db
                settings.currentRoute @?= Known 3
                settings.navigation @?= Known navigation
                -- A direct route ended and no origin: the stored ones go.
                writeSettings db (doc initialNavigation{leg = 2})
                ended <- settingsFrom <$> readSettings db
                ended.navigation @?= Known initialNavigation{leg = 2}
                let later =
                        settingsFrom . object $
                            [ ("currentRoute", String "M")
                            , ("navigation", Object (object [("leg", Number (-1))]))
                            ]
                later.currentRoute @?= NotUnderstood
                later.navigation @?= NotUnderstood
        , testCase "a camera lacking its bearing faces north; one this build cannot read is not understood" $ do
            let cameraOf members = (settingsFrom (object [("camera", Object (object members))])).camera
            cameraOf [("lat", Number 68), ("lon", Number 24), ("zoom", Number 10)]
                @?= Known Camera{center = Place{lat = 68, lon = 24}, zoom = 10, bearing = 0}
            for_
                [ [("lat", Number 68), ("lon", Number 24)]
                , [("lat", String "north"), ("lon", Number 24), ("zoom", Number 10)]
                , [("lat", Number 68), ("lon", Number 24), ("zoom", Number 10), ("bearing", String "up")]
                ]
                $ \members -> cameraOf members @?= NotUnderstood
        , testCase "an option or brightness not understood puts its key off limits and keeps its default" $ do
            let settings =
                    settingsFrom . object $
                        [ ("orientation", String "track-up")
                        , ("brightness", Number 7)
                        , ("grid", String "hidden")
                        ]
            offLimitsOf settings @?= Set.fromList [ToggleNorthUp, OpenBrightnessMenu]
            (startingMap settings).orientation @?= initialMapPage.orientation
            (startingMap settings).grid @?= GridHidden
        , testProperty "the settings saved are the settings read back, all of them understood" $
            forAllShrink genSaved shrinkSaved $ \(hue, brightness, page, camera, route, navigation) ->
                settingsFrom (settingsDoc hue brightness page camera route navigation)
                    === Settings
                        { hue = Known hue
                        , brightness = Known brightness
                        , orientation = Known page.orientation
                        , centering = Known page.centering
                        , presentPosition = Known page.presentPosition
                        , waypointData = Known page.waypointData
                        , bezel = Known page.bezel
                        , grid = Known page.grid
                        , camera = maybe Absent Known camera
                        , currentRoute = Known route
                        , navigation = Known navigation
                        }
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
                    (settingsFrom settings).hue @?= Known 200
                    startingMap (settingsFrom settings) @?= initialMapPage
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
                    let understood = settingsFrom settings
                    understood.hue @?= Known 200
                    understood.brightness @?= Known 0.5
                    startingMap understood @?= optionsPage
                    understood.camera @?= Known Camera{center = Place{lat = 68, lon = 24.1}, zoom = 12.5, bearing = 30}
                    offLimitsOf understood @?= Set.empty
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
                    (settingsFrom settings).currentRoute @?= Known 1
                    (settingsFrom settings).navigation
                        @?= Known initialNavigation{leg = 1, origin = Just Place{lat = 68, lon = 24}}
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
