module Chartta.SessionTest (tests) where

import Chartta.App (Effect (..), Event (..), Model (..), Scale (..))
import Chartta.Geo (Place (..))
import Chartta.Modes.Mode (Action (..))
import Chartta.Screen (view)
import Chartta.Points.Waypoint (Waypoint (..))
import Chartta.Session (Session (..), advance, open)
import Chartta.Store.Settings (Camera (..))
import Chartta.Tracking (Fix (..), LocationEvent (..), LocationTrouble (..), Tracking (..))
import Chartta.Wire (eventFrom, eventValue)
import Control.Monad (foldM)
import Chartta.Foreign (dispatch)
import Data.Aeson (Value (..), decodeStrict, encode, object, (.=))
import Data.ByteString.Lazy qualified as Lazy
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Foldable (toList)
import Data.Set qualified as Set
import Data.Time (UTCTime (..), fromGregorian, utc)
import System.FilePath ((</>))
import System.IO.Temp (withSystemTempDirectory)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

now :: UTCTime
now = UTCTime (fromGregorian 2026 7 1) 43200

pallas :: Place
pallas = Place{lat = 68.0, lon = 24.1}

fix :: Fix
fix = Fix pallas 5 now

-- | A session over a store of its own.
withSession :: (FilePath -> IO a) -> IO a
withSession run = withSystemTempDirectory "chartta" (\directory -> run (directory </> "chartta.sqlite"))

openAt :: FilePath -> IO Session
openAt path = open path "/maps/maastokartta.pmtiles"

send :: Session -> [Event] -> IO (Session, [Effect])
send session = foldM (\(current, _) event -> advance now event current) (session, [])

-- | Every event a screen says a press sends.
pressable :: Value -> [Value]
pressable value = case value of
    Object members ->
        [event | (key, event) <- KeyMap.toList members, key `elem` ["event", "expand", "close", "forward", "back"]]
            <> concatMap pressable (KeyMap.elems members)
    Array values -> concatMap pressable (toList values)
    _ -> []

tests :: TestTree
tests =
    testGroup
        "Session"
        [ testCase "a waypoint dropped is there when the store opens again" $ withSession $ \path -> do
            session <- openAt path
            (dropped, _) <- send session [Key TogglePoint, Key ToggleAdd, Tap pallas Nothing]
            map (.position) dropped.model.waypoints @?= [pallas]
            reopened <- openAt path
            reopened.model.waypoints @?= dropped.model.waypoints
        , testCase "an option set is set when the store opens again, on the main page" $ withSession $ \path -> do
            session <- openAt path
            (set, _) <- send session [Key ToggleShow, Key ToggleGrid]
            reopened <- openAt path
            assertBool "the grid's setting changed" (reopened.model.mode /= session.model.mode)
            (back, _) <- send set [Key ToggleShow]
            reopened.model.mode @?= back.model.mode
        , testCase "centering with no fix asks for one, and centers on the one that comes" $ withSession $ \path -> do
            session <- openAt path
            (asked, effects) <- send session [Key ToggleCenter]
            effects @?= [Locate]
            (located, centered) <- send asked [Located (Just fix)]
            assertBool "the map centers on the fix" (CenterOn pallas `elem` centered)
            located.model.tracking.here @?= Just pallas
        , testCase "every press a screen offers is an event the core takes" $ withSession $ \path -> do
            session <- openAt path
            let screens =
                    [ [Key TogglePoint]
                    , [Key ToggleRoute]
                    , [Key ToggleRouteMenu]
                    , [Key TogglePointMenu]
                    , [Key OpenBrightnessMenu]
                    , [Key TogglePoint, Key ToggleAdd, Tap pallas Nothing]
                    ]
            mapM_
                ( \script -> do
                    (shown, _) <- send session script
                    let offered = pressable (view utc now shown.model)
                    assertBool "the screen offers presses" (not (null offered))
                    assertBool "each is an event" (all ((/= Nothing) . eventFrom) offered)
                )
                screens
        , testCase "the C entry point opens the app and answers an event with a screen" $ withSession $ \path -> do
            started <- dispatch (Lazy.toStrict (encode (object ["start" .= object ["store" .= path, "archive" .= ("/maps/a.pmtiles" :: String)]])))
            decodeStrict started @?= Just (object ["started" .= True])
            answer <- dispatch (Lazy.toStrict (encode (object ["zone" .= (120 :: Int), "event" .= eventValue (Key ToggleNorthUp)])))
            case decodeStrict answer of
                Just (Object members) -> do
                    assertBool "a screen" (KeyMap.member "screen" members)
                    assertBool "its effects" (KeyMap.member "effects" members)
                _ -> assertBool "an object" False
        , testCase "an event is read back from its JSON as it was" $
            mapM_
                (\event -> eventFrom (eventValue event) @?= Just event)
                [ Key ToggleNorthUp
                , Key CloseMenu
                , Tap pallas Nothing
                , Tap pallas (Just 3)
                , Box (Set.fromList [1, 4])
                , Location TrackingStarted
                , Location (FixEvent fix)
                , Location (Unavailable Off)
                , Location (Unavailable Refused)
                , Tick
                , Checked Nothing
                , Checked (Just fix)
                , Located Nothing
                , Located (Just fix)
                , CameraRest (Camera pallas 12.5 30)
                , Scaled (Scale 8.5 400 800)
                , DragBrightness (-0.25)
                , DragHue 0.5
                , ConfirmDelete
                , ConfirmRouteDelete
                , RouteSlot 2
                , RouteMenuPress 5
                , PointInfo 7
                , PointRow 7
                , ClearAdvisories
                , EnterText "CAMP"
                , Choose 1
                , Look
                ]
        ]
