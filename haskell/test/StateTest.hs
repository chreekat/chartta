module StateTest (tests) where

import Data.Aeson (Value, toJSON)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

import Chartta.Archive (Kind (..))
import Chartta.Camera (Camera (..), Point (..), Size (..), beginning)
import Chartta.Hand (Change (..), Touch (..))
import Chartta.Mode
import Chartta.Settings (settingsFrom)
import Chartta.State
import ShellTest (middleOf, shownIn)

-- | The app as it opens on this display with these settings, at 0 s.
fresh :: Map Text Value -> State
fresh stored =
    fst (step (Resized Size{width = 411.4, height = 866.3}) (started (settingsFrom stored) (Set.singleton Vector) 0))

-- | The state after these events, and all that was saved on the way.
after :: [Event] -> State -> (State, [Map Text Value])
after events state = foldl next (state, []) events
    where
        next (now, saved) event = let (then', more) = step event now in (then', saved <> [more | not (Map.null more)])

touch :: Double -> Change -> Point -> Event
touch time change at = Touched Touch{time, change, fingers = Map.singleton 0 at}

tap :: Point -> [Event]
tap at = [touch 1 (Landed 0) at, touch 1.05 (Lifted 0) at]

-- | A finger that goes from one point down by these dp, in ten moves, and
-- lifts after resting.
dragged :: Point -> Double -> [Event]
dragged from down =
    [touch 1 (Landed 0) from]
        <> [touch (1 + n / 100) Moved (at (n / 10)) | n <- [1 .. 10]]
        <> [touch 1.5 (Lifted 0) (at 1)]
    where
        at part = Point{x = from.x, y = from.y + down * part}

labelOf :: State -> Text -> IO Point
labelOf state text = maybe (fail (show text <> " is not shown")) (pure . middleOf) (shownIn (screen state) text)

clear :: Point
clear = Point{x = 200, y = 300}

near :: Double -> Double -> Bool
near a b = abs (a - b) < 1e-6

tests :: TestTree
tests =
    testGroup
        "State"
        [ testCase "a tap on a key presses it, and its setting is saved" $ do
            nUp <- labelOf (fresh Map.empty) "N-UP"
            let (state, saved) = after (tap nUp) (fresh Map.empty)
            (mapOf state.mode).orientation @?= Free
            saved @?= [Map.singleton "orientation" (toJSON ("free" :: Text))]
        , testCase "a finger that slides off a key doesn't press it, or move the map" $ do
            nUp <- labelOf (fresh Map.empty) "N-UP"
            let (state, saved) = after (dragged nUp 100) (fresh Map.empty)
            state.mode @?= (fresh Map.empty).mode
            state.camera @?= (fresh Map.empty).camera
            saved @?= []
        , testCase "a drag moves the map, which is saved once, when it is at rest" $ do
            let (moved, during) = after (init (dragged clear 100)) (fresh Map.empty)
                (_, saved) = after (dragged clear 100) (fresh Map.empty)
            assertBool "north of where it was" (moved.camera.center /= beginning.center)
            during @?= []
            map Map.keys saved @?= [["camera"]]
        , testCase "a swipe glides on, and is saved where it ends" $ do
            let swipe = init (dragged clear 100) <> [touch 1.105 (Lifted 0) Point{x = 200, y = 400}]
                (gliding, during) = after swipe (fresh Map.empty)
                (rested, saved) = after [Framed (1.105 + n / 60) | n <- [1 .. 120]] gliding
            moving gliding @?= True
            during @?= []
            moving rested @?= False
            assertBool "further" (rested.camera.center /= gliding.camera.center)
            map Map.keys saved @?= [["camera"]]
        , testCase "a finger stops a glide, and leaving the app does too" $ do
            let (gliding, _) = after (init (dragged clear 100) <> [touch 1.105 (Lifted 0) Point{x = 200, y = 400}]) (fresh Map.empty)
            moving (fst (after [touch 1.2 (Landed 0) clear] gliding)) @?= False
            moving (fst (after [WentAway] gliding)) @?= False
            map Map.keys (snd (after [WentAway] gliding)) @?= [["camera"]]
        , testCase "a drag up in the zoom menu zooms out, down zooms in, and a tap in it closes it" $ do
            zoomKey <- labelOf (fresh Map.empty) "ZOOM"
            let (open, _) = after (tap zoomKey) (fresh Map.empty)
            out <- labelOf open "OUT"
            let from = out{y = out.y + 150}
                zoomed by = (fst (after (dragged from by) open)).camera.zoom - open.camera.zoom
            assertBool (show (zoomed (-146))) (near (zoomed (-146)) (-2))
            assertBool (show (zoomed 82)) (near (zoomed 82) 1)
            (mapOf (fst (after (dragged from 82) open)).mode).menu @?= Just ZoomMenu
            (mapOf (fst (after (tap from) open)).mode).menu @?= Nothing
        , testCase "a drag up half the brightness menu brightens by half the range" $ do
            let dim = Map.fromList [("brightness", toJSON (0.3 :: Double))]
            show' <- labelOf (fresh dim) "SHOW"
            let (page, _) = after (tap show') (fresh dim)
            bright <- labelOf page "BRIGHT"
            let (open, _) = after (tap bright) page
            value <- labelOf open "30%"
            let (state, saved) = after (dragged value (-186)) open
            assertBool (show state.brightness) (near state.brightness 0.7)
            map Map.keys saved @?= [["brightness"]]
        , testCase "N-UP turns a map that was turned back to north" $ do
            let turned = fresh (Map.fromList [("orientation", toJSON ("free" :: Text))])
                state = turned{camera = beginning{bearing = 40}}
            nUp <- labelOf state "N-UP"
            (fst (after (tap nUp) state)).camera.bearing @?= 0
        , testCase "the map's credit shows for two minutes, or until it is cleared" $ do
            let state = fresh Map.empty
                credit now = shownIn (screen now) "MAP © OPENSTREETMAP"
            assertBool "at first" (credit (fst (after [Ticked 119] state)) /= Nothing)
            credit (fst (after [Ticked 120] state)) @?= Nothing
            clr <- labelOf state "CLR"
            credit (fst (after (tap clr) state)) @?= Nothing
        , testCase "a touch that Android takes back presses nothing" $ do
            nUp <- labelOf (fresh Map.empty) "N-UP"
            let (state, _) = after [touch 1 (Landed 0) nUp, touch 1.1 Cancelled nUp, touch 1.2 (Lifted 0) nUp] (fresh Map.empty)
            (mapOf state.mode).orientation @?= NorthUp
        ]
