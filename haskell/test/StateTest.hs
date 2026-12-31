module StateTest (tests) where

import Data.Aeson (Value, toJSON)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import GHC.Generics (Generic)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck
    ( Arbitrary (..)
    , Property
    , conjoin
    , counterexample
    , elements
    , frequency
    , genericShrink
    , testProperty
    , (===)
    )

import CameraTest (AnyCamera (..), AnyPoint (..))
import Chartta.Archive (Kind (..))
import Chartta.Camera (Camera (..), Place (..), Point (..), Size (..), beginning)
import Chartta.Hand (Change (..), Touch (..))
import Chartta.Mode
import Chartta.Settings (settingsDoc, settingsFrom)
import Chartta.Sheets (Held (..), Sheet (..))
import Chartta.Shell (Screen (..))
import Chartta.State
import Chartta.Style (Whereabouts (..))
import Chartta.Tracking (Fix (..), Freshness (..), Report (..), Trouble (..))
import ShellTest (middleOf, shownIn)

-- | The app as it opens on this display with these settings, at 0 s.
fresh :: Map Text Value -> State
fresh stored =
    fst (after [Resized Size{width = 411.4, height = 866.3}, Found 0 (sheetOf Vector)] (started (settingsFrom stored)))

sheetOf :: Kind -> Map Sheet Held
sheetOf kind = Map.singleton Sheet{zoom = 0, column = 0, row = 0} Held{map = "/sheet", kind, contours = Nothing}

-- | The state after these events, and all that was saved on the way.
after :: [Event] -> State -> (State, [Map Text Value])
after events state = foldl next (state, []) events
    where
        next (now, saved) event =
            let (then', effects) = step now event in (then', saved <> [settings | Save settings <- effects])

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

here, there :: Place
here = Place{lat = 68.17315, lon = 24.0921}
there = Place{lat = 68.2, lon = 24.1}

fixed :: Double -> Place -> Report
fixed at place = Fixed Fix{place, accuracy = Just 12, at}

clear :: Point
clear = Point{x = 200, y = 300}

near :: Double -> Double -> Bool
near a b = abs (a - b) < 1e-6

-- | What can happen while someone uses the app. A finger is where it last
-- was until it moves.
data Doing
    = Land Int AnyPoint
    | MoveTo Int AnyPoint
    | Lift Int
    | TakeBack
    | Wait
    | -- | To where this one looks.
      Walk AnyCamera
    | Leave
    | Turn
    deriving (Show, Generic)

instance Arbitrary Doing where
    arbitrary =
        frequency
            [ (4, Land <$> finger <*> arbitrary)
            , (12, MoveTo <$> finger <*> arbitrary)
            , (4, Lift <$> finger)
            , (1, pure TakeBack)
            , (4, pure Wait)
            , (2, Walk <$> arbitrary)
            , (1, elements [Leave, Turn])
            ]
        where
            finger = elements [0, 1, 2]
    shrink = genericShrink

-- | The events of it all, 10 ms apart, as Android would tell them; what
-- can't happen is left out.
eventsOf :: [Doing] -> [Event]
eventsOf = go Map.empty . zip [1, 1.01 ..]
    where
        go _ [] = []
        go down ((time, doing) : rest) = case doing of
            Land finger (AnyPoint at)
                | Map.notMember finger down ->
                    told (Landed finger) (Map.insert finger at down) (Map.insert finger at down)
            MoveTo finger (AnyPoint at)
                | Map.member finger down -> told Moved (Map.insert finger at down) (Map.insert finger at down)
            Lift finger
                | Map.member finger down -> told (Lifted finger) down (Map.delete finger down)
            TakeBack | not (Map.null down) -> told Cancelled down Map.empty
            Wait -> Framed time : go down rest
            Walk (AnyCamera to) -> Reported (fixed time to.center) : go down rest
            Leave -> WentAway : go down rest
            Turn -> Resized Size{width = 866.3, height = 411.4} : go down rest
            _ -> go down rest
            where
                told change fingers next = Touched Touch{time, change, fingers} : go next rest

-- | Whatever happens, then the fingers lift and a glide has its time.
left :: [Doing] -> (State, [Map Text Value])
left doings =
    after (eventsOf (doings <> (Lift <$> [0, 1, 2])) <> [Framed (1000 + n / 60) | n <- [0 .. 200]]) (fresh Map.empty)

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
            assertBool "not again for the same map" $
                credit (fst (after [Ticked 120, Found 130 (sheetOf Vector)] state)) == Nothing
            credit (fst (after [Ticked 120] state)) @?= Nothing
            clr <- labelOf state "CLR"
            credit (fst (after (tap clr) state)) @?= Nothing
        , testCase "sheets are looked for whenever the app comes up, and drawn when they are others" $ do
            let state = fresh Map.empty
            snd (step state CameUp) @?= [FindSheets]
            snd (step state (Found 5 (sheetOf Vector))) @?= []
            let (other, effects) = step state (Found 5 (sheetOf Raster))
            effects @?= [DrawSheets]
            assertBool "whose they are" (shownIn (screen other) "MAP © MAANMITTAUSLAITOS" /= Nothing)
            shownIn (screen other) "MAP © OPENSTREETMAP" @?= Nothing
        , testCase "the phone's position is asked for once, and only a second refusal is told" $ do
            let refused = Reported (Unavailable Refused)
                (once, effects) = step (fresh Map.empty) refused
                (twice, more) = step once refused
                told state = shownIn (screen state) "LOCATION REFUSED" /= Nothing
            snd (step (fresh Map.empty) CameToFront) @?= [FollowPosition]
            effects @?= [AskForPosition]
            told once @?= False
            more @?= []
            told twice @?= True
        , testCase "a cleared advisory comes back only once it has ended and begun again" $ do
            let off = Reported (Unavailable Off)
                told now = shownIn (screen now) "LOCATION OFF" /= Nothing
                (state, _) = after [off] (fresh Map.empty)
            told state @?= True
            clr <- labelOf state "CLR"
            let (cleared', _) = after (tap clr <> [off]) state
            told cleared' @?= False
            told (fst (after [Reported (Following 3), off] cleared')) @?= True
        , testCase "under the crosshairs the map goes where the phone does, and fingers can't take it away" $ do
            let state = fst (after [Reported (fixed 1 here)] (fresh Map.empty))
                free = fst (after (tap clear) state)
            free.camera @?= beginning
            nUp <- labelOf state "N-UP"
            let (kept, _) = after (tap nUp{y = nUp.y + 56}) state
            kept.camera.center @?= here
            (fst (after (dragged clear 100) kept)).camera.center @?= here
            let (moved, saved) = after [Reported (fixed 2 there)] kept
            moved.camera @?= beginning{center = there}
            -- It would else be saved every second.
            saved @?= []
            map Map.keys (snd (after [WentAway] moved)) @?= [["camera"]]
        , testCase "the position's window shows while POSITION is on, and the circle of its accuracy with it" $ do
            let state = fst (after [Reported (fixed 1 here)] (fresh Map.empty))
                circle now = (.accuracy) =<< whereabouts now
            position <- labelOf state "POSITION"
            let (shown, _) = after (tap position) state
                (stale, _) = after [Ticked 100] shown
            (screen state).position @?= Nothing
            fmap length (screen shown).position @?= Just 2
            circle state @?= Nothing
            circle shown @?= Just 12
            circle stale @?= Nothing
            fmap (.freshness) (whereabouts stale) @?= Just Stale
            util <- labelOf shown "UTIL"
            (screen (fst (after (tap util) shown))).position @?= Nothing
        , testProperty "whatever the fingers do, the map comes to rest, and somewhere that can be shown" $ \doings ->
            let (state, _) = left doings
             in counterexample (show state.camera) $
                    conjoin
                        [ state.hand === Idle
                        , within' "latitude" (-90, 90) state.camera.center.lat
                        , within' "longitude" (-180, 180) state.camera.center.lon
                        , within' "zoom" (0, 25) state.camera.zoom
                        , within' "bearing" (0, 360) state.camera.bearing
                        , within' "brightness" (0, 1) state.brightness
                        ]
        , testProperty "whatever the fingers do, what was saved is how the app is left" $ \doings ->
            let (state, saved) = left doings
                start = fresh Map.empty
             in Map.unions (reverse saved <> [start.saved])
                    === settingsDoc state.hue state.brightness (mapOf state.mode) state.camera
        , testCase "a touch that Android takes back presses nothing" $ do
            nUp <- labelOf (fresh Map.empty) "N-UP"
            let (state, _) = after [touch 1 (Landed 0) nUp, touch 1.1 Cancelled nUp, touch 1.2 (Lifted 0) nUp] (fresh Map.empty)
            (mapOf state.mode).orientation @?= NorthUp
        ]
    where
        within' :: String -> (Double, Double) -> Double -> Property
        within' what (low, high) value = counterexample (what <> " " <> show value) (value >= low && value <= high)
