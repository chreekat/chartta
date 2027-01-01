module StateTest (tests) where

import Data.Aeson (Value, object, toJSON, (.=))
import Data.Fixed (mod')
import Data.Foldable (for_)
import Data.List (find)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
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
import Chartta.Clock (Clock (..))
import Chartta.Closing (Ahead (..))
import Chartta.Documents (Changes (..), Edits (..))
import Chartta.Downloads (Piece (..))
import Chartta.Drawing (Rect (..))
import Chartta.Fetch (Failure (..))
import Chartta.Hand (Change (..), Touch (..))
import Chartta.Mode
import Chartta.PointMenu (Listing (..), Row (..))
import Chartta.PointPage (reviewed)
import Chartta.Points (Waypoint (..))
import Chartta.Routes (Navigation (..), Plan (..), Routes (..), setOut, theRoute)
import Chartta.Settings (settingsDoc, settingsFrom)
import Chartta.Sheets (Held (..), Part (..), Sheet (..))
import Chartta.Shell (Screen (..), fieldIn)
import Chartta.State
import Chartta.Style (Whereabouts (..))
import Chartta.Tracking (Fix (..), Freshness (..), Report (..), Trouble (..))
import ShellTest (middleOf, shownIn)

-- | The app as it opens on this display with these settings, at 0 s.
fresh :: Map Text Value -> State
fresh stored =
    fst
        ( after
            [Resized Size{width = 411.4, height = 866.3}, Found 0 (sheetOf Vector)]
            (started noon True (settingsFrom stored) Map.empty Map.empty)
        )

-- | On 2026-01-01, in UTC.
noon :: Clock
noon = Clock{time = 1767268800, ahead = 0}

sheetOf :: Kind -> Map Sheet Held
sheetOf kind =
    Map.singleton
        Sheet{zoom = 0, column = 0, row = 0}
        Held{map = "/sheet", kind, contours = Nothing, elevation = Nothing, origins = Map.empty}

-- | The state after these events, and all that was saved on the way.
after :: [Event] -> State -> (State, [Map Text Value])
after events state = foldl next (state, []) events
    where
        next (now, saved) event =
            let (then', changes) = storing now event in (then', saved <> map (.settings) changes)

-- | The state after this event and the saves it asks for, which all succeed.
storing :: State -> Event -> (State, [Changes])
storing state event = (foldl (\now it -> fst (step now (Saved it))) next changes, changes)
    where
        (next, effects) = step state event
        changes = [it | Save it <- effects]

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
            assertBool "at first" (credit (fst (after [Ticked 119 noon] state)) /= Nothing)
            assertBool "not again for the same map" $
                credit (fst (after [Ticked 120 noon, Found 130 (sheetOf Vector)] state)) == Nothing
            credit (fst (after [Ticked 120 noon] state)) @?= Nothing
            clr <- labelOf state "CLR"
            credit (fst (after (tap clr) state)) @?= Nothing
        , testCase "sheets are looked for whenever the app comes up, and drawn when they are others" $ do
            let state = fresh Map.empty
            take 1 (snd (step state CameUp)) @?= [FindSheets]
            snd (step state (Found 5 (sheetOf Vector))) @?= []
            let (other, effects) = step state (Found 5 (sheetOf Raster))
            effects @?= [DrawSheets]
            assertBool "whose they are" (shownIn (screen other) "MAP © MAANMITTAUSLAITOS" /= Nothing)
            shownIn (screen other) "MAP © OPENSTREETMAP" @?= Nothing
        , testCase "what the display lacks is fetched, one after another, and drawn once it is there" $ do
            let (up, effects) = step (fresh Map.empty) CameUp
                world = Sheet{zoom = 0, column = 0, row = 0}
                coarse = Sheet{zoom = 6, column = 36, row = 15}
                came = sheetOf Vector Map.! world
            effects @?= [FindSheets, Fetch 1 Piece{sheet = coarse, part = MapPart}]
            let (some, none) = step up (Came 1 42)
            none @?= []
            assertBool "how much" (shownIn (screen some) "MAP 42%" /= Nothing)
            let (next, more) = step some (Fetched 9 1 (Right came))
            more @?= [DrawSheets, Fetch 2 Piece{sheet = Sheet{zoom = 9, column = 290, row = 122}, part = MapPart}]
            shownIn (screen next) "MAP 42%" @?= Nothing
            -- Late news of what is no longer asked for.
            step next (Fetched 9 1 (Left NotServed)) @?= (next, [])
            step next (Came 1 50) @?= (next, [])
        , testCase "out of sight what comes is followed by the next, but no failure by another try" $ do
            let (away, _) = after [CameUp, WentAway] (fresh Map.empty)
                (failed, effects) = step away (Fetched 9 1 (Left NoAnswer))
            effects @?= []
            snd (step away (Fetched 9 1 (Left Interrupted))) @?= [Fetch 2 Piece{sheet = Sheet{zoom = 6, column = 36, row = 15}, part = MapPart}]
            snd (step failed (Reported (fixed 100 here))) @?= []
            snd (step failed CameUp) @?= [FindSheets, Fetch 2 Piece{sheet = Sheet{zoom = 6, column = 36, row = 15}, part = MapPart}]
        , testCase "what the service has of a sheet held is asked, and the newer map that it has drawn once it came" $ do
            let held path = Held{map = path, kind = Vector, contours = Just "/contours", elevation = Nothing, origins = Map.empty}
                world = Sheet{zoom = 0, column = 0, row = 0}
                (_, asking) = step up (Found 1 (Map.singleton world (held "/old")))
                up = (fst (after [Resized Size{width = 411.4, height = 866.3}, CameUp] (started noon True (settingsFrom Map.empty) Map.empty Map.empty))){camera = Camera{center = Place{lat = 0, lon = 0}, zoom = 3, bearing = 0}}
                asked = fst (step up (Found 1 (Map.singleton world (held "/old"))))
                (renewing, renew) = step asked (Learned 2 1 (Right (Map.singleton MapPart "new", held "/old")))
            [effect | effect <- asking, effect `elem` [DrawSheets, AskAbout 1 world]] @?= [DrawSheets, AskAbout 1 world]
            renew @?= [Renew 2 Piece{sheet = world, part = MapPart}]
            (renewing.sheets Map.! world).map @?= "/old"
            snd (step renewing (Fetched 3 2 (Right (held "/new")))) @?= [DrawSheets]
            snd (step renewing (Fetched 3 2 (Left DataSaved))) @?= []
        , testCase "nothing is fetched where there is no service, or before the phone's sheets are known" $ do
            let first = started noon True (settingsFrom Map.empty) Map.empty Map.empty
                without = started noon False (settingsFrom Map.empty) Map.empty Map.empty
                sized = Resized Size{width = 411.4, height = 866.3}
                fetches state = [() | Fetch _ _ <- snd (after' [sized, CameUp] state)]
                after' events state = foldl (\(now, all') event -> (all' <>) <$> step now event) (state, []) events
            fetches first @?= []
            fetches without @?= []
            snd (step (fst (after [sized, CameUp] without)) (Found 1 Map.empty)) @?= []
        , testCase "NO MAP DETAIL HERE shows where the service has none, MAP DOWNLOAD FAILED where it gives no answer" $ do
            let told why = (screen (fst (after [CameUp, Fetched 9 1 (Left why)] (fresh Map.empty)))).advisories
            told NotServed @?= ["NO MAP DETAIL HERE", "MAP © OPENSTREETMAP"]
            told NoAnswer @?= ["MAP DOWNLOAD FAILED", "MAP © OPENSTREETMAP"]
            told Interrupted @?= ["MAP © OPENSTREETMAP"]
        , testCase "DELETE MAPS asks first; then all go, and those of the display come anew" $ do
            let press' label state = do
                    at <- labelOf state label
                    pure (step (fst (step state (touch 1 (Landed 0) at))) (touch 1.05 (Lifted 0) at))
                (up, _) = after [CameUp] (fresh Map.empty)
            (util, _) <- press' "UTIL" up
            (asking, none) <- press' "DELETE" util
            none @?= []
            (kept, nothing) <- press' "NO" asking
            nothing @?= []
            kept.sheets @?= up.sheets
            (emptied', effects) <- press' "YES" asking
            emptied'.sheets @?= Map.empty
            effects @?= [EmptyMaps, DrawSheets, Fetch 2 Piece{sheet = Sheet{zoom = 0, column = 0, row = 0}, part = MapPart}]
        , testCase "DELETE MAPS can't be pressed where no service brings them back" $ do
            let (up, _) = after [Resized Size{width = 411.4, height = 866.3}, CameUp, Found 0 (sheetOf Vector)] (started noon False (settingsFrom Map.empty) Map.empty Map.empty)
            util <- labelOf up "UTIL"
            let (open, _) = after (tap util) up
            delete <- labelOf open "DELETE"
            let (pressed, _) = after (tap delete) open
            pressed.mode @?= open.mode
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
                (stale, _) = after [Ticked 100 noon] shown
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
                    === settingsDoc state.hue state.brightness (mapOf state.mode) state.camera state.plan.routes.current state.plan.navigation
        , testCase "POINT reviews the first point, and a tap on the map the one that it touches" $ do
            let points = Map.fromList [(n, object ["lat" .= lat, "lon" .= (24.1 :: Double)]) | (n, lat) <- [(4, 68), (2, 68.05 :: Double)]]
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) points Map.empty)
                underReview now = (reviewed =<< pointPageIn now.mode, Text.take 3 . head' <$> (screen now).review)
                head' = foldr const ""
                middle = Point{x = 206, y = 433.5}
            underReview (fst (after (tap middle) state)) @?= (Nothing, Nothing)
            point <- labelOf state "POINT"
            let (opened, _) = after (tap point) state
                (tapped, saved) = after (tap middle) opened
            underReview opened @?= (Just 2, Just "W02")
            underReview tapped @?= (Just 4, Just "W04")
            saved @?= []
            tapped.camera @?= state.camera
            -- Neither a tap beside them nor a drag from one is for a point.
            underReview (fst (after (tap clear{y = 600}) tapped)) @?= (Just 4, Just "W04")
            underReview (fst (after (dragged middle 100) opened)) @?= (Just 2, Just "W02")
            (screen tapped).position @?= Nothing
        , testCase "points can be added, named, boxed and deleted by finger, and each is saved once it is whole" $ do
            let middle = Point{x = 206, y = 433.5}
                saves = foldl (\(now, all') event -> let (then', changes) = storing now event in (then', all' <> map (.points) changes))
                press' label state = (\at -> fst (saves (state, []) (tap at))) <$> labelOf state label
            open <- press' "POINT" (fresh Map.empty)
            adding <- press' "ADD" open
            (screen adding).review @?= Just (Text.justifyLeft 35 ' ' <$> ["W01 ...", "", ""])
            let (typing, none) = saves (adding, []) (tap middle)
            none @?= []
            length (pointMarks typing) @?= 1
            labeling <- press' "BREAK" typing
            let (named, saved) = saves (labeling, []) [Entered "lunch"]
            map (Map.keys . (.patches)) saved @?= [[1]]
            assertBool "under the finger" (maybe False (\it -> near it.place.lat beginning.center.lat && near it.place.lon beginning.center.lon) (Map.lookup 1 named.plan.points))
            fmap (take 1 . map (Text.take 12)) (screen named).review @?= Just ["W01 BR LUNCH"]
            deleting <- press' "DEL" named
            many <- press' "MULTIPLE" deleting
            let corner = Point{x = 150, y = 350}
                (boxed', nothing) = saves (many, []) [touch 1 (Landed 0) corner, touch 1.1 Moved middle{x = 260, y = 500}]
            nothing @?= []
            boxed'.camera @?= many.camera
            assertBool "drawn" ((screen boxed').box /= Nothing)
            let (selected, _) = saves (boxed', []) [touch 1.2 (Lifted 0) middle{x = 260, y = 500}]
            (screen selected).box @?= Nothing
            yes <- labelOf selected "YES"
            let (gone, deleted) = saves (selected, []) (tap yes)
            gone.plan.points @?= Map.empty
            map (.deleted) deleted @?= [Set.singleton 1]
        , testCase "what a failed save left out is in the next one, whole" $ do
            let press' label state = (\at -> fst (after (tap at) state)) <$> labelOf state label
                failing state events = foldl (\(now, _) event -> step now event) (state, []) events
                pointsIn effects = [changes.points.patches | Save changes <- effects]
            labeling <- press' "BREAK" . fst . after (tap Point{x = 206, y = 433.5}) =<< press' "ADD" =<< press' "POINT" (fresh Map.empty)
            let (made, first) = step labeling (Entered "lunch")
                told state = "SAVE FAILED" `elem` (screen state).advisories
                failed = fst (step made SaveFailed)
                (later, second) = failing made [WentAway]
                (kept, _) = storing later WentAway
            Map.keys <$> pointsIn first @?= [[1]]
            pointsIn second @?= pointsIn first
            snd (storing kept WentAway) @?= []
            map told [made, failed, fst (step failed (Ticked 2 noon)), fst (storing failed CameUp)] @?= [False, True, True, False]
            snd (step made SaveFailed) @?= []
            -- With the phone in a pocket, nothing else comes.
            [changes | Save changes <- snd (step failed (Reported (fixed 1 here)))] @?= [changes | Save changes <- snd (step failed WentAway)]
            [changes | Save changes <- snd (step failed (Reported (fixed 1 here)))] == [] @?= False
        , testCase "a tap that strays a little picks its point and leaves the map where it was" $ do
            let points = Map.singleton 1 (object ["lat" .= beginning.center.lat, "lon" .= beginning.center.lon])
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) points Map.empty)
                middle = Point{x = 206, y = 433.5}
            open <- (\at -> fst (after (tap at) state)) <$> labelOf state "POINT"
            let landed = fst (after [touch 1 (Landed 0) middle, touch 1.1 Moved middle{x = 218}] open)
                further = fst (after [touch 1.2 Moved middle{x = 230}, touch 1.3 Moved middle{x = 260}] landed)
            landed.camera @?= open.camera
            let picked = fst (after [touch 1.2 (Lifted 0) middle{x = 218}] landed)
            picked.camera @?= open.camera
            (reviewed =<< pointPageIn picked.mode) @?= Just 1
            assertBool "a swipe still moves it" (further.camera /= open.camera)
        , testCase "a place that can't be read is refused, and the prompt stays, above the keyboard" $ do
            let press' label state = (\at -> fst (after (tap at) state)) <$> labelOf state label
            placing <-
                (fst . after [Entered "x"] <$>)
                    . press' "PARKING"
                    =<< press' "TYPE>"
                    =<< press' "ADD"
                    =<< press' "POINT" (fresh Map.empty)
            let (still, effects) = step placing (Entered "N99")
                field state = fst <$> fieldIn (screen state)
                (high, _) = step still (Covered 300)
            effects @?= [Refuse]
            still @?= placing
            fmap (.bottom) (field still) @?= Just (866.3 - 56 - 8 - (2.5 + 14 * 0.95 - 14 * 0.832))
            fmap (.bottom) (field high) @?= Just (866.3 - 300 - 8 - (2.5 + 14 * 0.95 - 14 * 0.832))
        , testCase "PT MENU lists the points: a swipe rolls onto a row, and a tap on one goes to its point" $ do
            let points = Map.fromList [(n, object ["lat" .= (68 + fromIntegral n / 10 :: Double), "lon" .= (24 :: Double)]) | n <- [1 .. 8 :: Int]]
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) points Map.empty)
                press' label now = (\at -> fst (after (tap at) now)) <$> labelOf now label
                first now = (.index) <$> (find (\row -> fromIntegral row.order * 56 == now.scrolled) . (.rows) =<< (screen now).listing)
                on now = maybe 0 (\it -> it.page) (screen now).listing
                swipe from to = [touch 1 (Landed 0) from] <> [touch (1 + n / 100) Moved from{y = from.y + (to - from.y) * n / 10} | n <- [1 .. 10]] <> [touch 1.1 (Lifted 0) from{y = to}]
                frames = [Framed (1.1 + n / 60) | n <- [1 .. 200]]
            menu <- press' "PT MENU" =<< press' "POINT" state
            first menu @?= Just 1
            on menu @?= 1
            -- Two rows' way, but slowly: held at the end.
            let from = Point{x = 150, y = 600}
                held = fst (after (init (swipe from 480) <> [touch 1.5 (Lifted 0) from{y = 480}] <> [Framed (1.5 + n / 60) | n <- [1 .. 200]]) menu)
            held.hand @?= Idle
            held.scrolled @?= 2 * 56
            first held @?= Just 3
            let flung = fst (after (swipe from 400 <> frames) menu)
            flung.hand @?= Idle
            flung.scrolled @?= 6 * 56
            on flung @?= 2
            -- A touch that stops it is for nothing more, and leaves it on a row.
            let stopped = fst (after (swipe from 540 <> take 3 frames <> tap from <> [Framed (1.1 + n / 60) | n <- [1 .. 200]]) menu)
            (stopped.mode, stopped.hand) @?= (menu.mode, Idle)
            stopped.scrolled `mod'` 56 @?= 0
            row <- labelOf held "W04 WP          N68 24.00 E024 0.00"
            let (gone, _) = after (tap row) held
            (reviewed =<< pointPageIn gone.mode) @?= Just 4
            assertBool "there" (abs (gone.camera.center.lat - 68.4) < 1e-9 && abs (gone.camera.center.lon - 24) < 1e-9)
        , testCase "each point's elevation is asked for once its sheet is here, and again once the maps are deleted" $ do
            let points = Map.singleton 1 (object ["lat" .= (68 :: Double), "lon" .= (24.1 :: Double)])
                place = Place{lat = 68, lon = 24.1}
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}, CameUp] (started noon True (settingsFrom Map.empty) points Map.empty)
                sheet elevation = Map.singleton Sheet{zoom = 9, column = 290, row = 122} Held{map = "/sheet", kind = Vector, contours = Nothing, elevation, origins = Map.empty}
                asks effects = [places | Measure places <- effects]
                (without, none) = step state (Found 1 (sheet Nothing))
                (asking, once) = step without (Found 2 (sheet (Just "/heights")))
                (told, never) = step asking (Measured (Map.singleton place 511.6))
            asks none @?= []
            asks once @?= [Map.singleton "/heights" (Set.singleton place)]
            asks never @?= []
            asks (snd (step told (Found 3 (sheet (Just "/heights"))))) @?= []
            open <- (\at -> fst (after (tap at) told)) <$> labelOf told "POINT"
            (Text.takeEnd 9 . last <$> (screen open).review) @?= Just "    512 M"
            util <- (\at -> fst (after (tap at) told)) <$> labelOf told "UTIL"
            asked <- (\at -> fst (after (tap at) util)) <$> labelOf util "DELETE"
            emptied <- (\at -> fst (after (tap at) asked)) <$> labelOf asked "YES"
            asks (snd (step emptied (Found 4 (sheet (Just "/again"))))) @?= [Map.singleton "/again" (Set.singleton place)]
        , testCase "a route is drawn, reviewed, and saved with its points, and opens as it was left" $ do
            let press' label state = (\at -> fst (after (tap at) state)) <$> labelOf state label
                saves = foldl (\(now, all') event -> let (then', changes) = storing now event in (then', all' <> changes))
                spots = [Point{x = 120, y = 300 + 60 * n} | n <- [0 .. 4]]
            drawing <- press' "DRAW" =<< press' "ROUTE" (fresh Map.empty)
            (screen drawing).review @?= Just (Text.justifyLeft 35 ' ' <$> ["W01 ...", "", ""])
            let (drawn, changes) = saves (drawing, []) (concatMap tap spots)
                fifth = fst <$> Map.lookupMax drawn.plan.points
            (theRoute drawn.plan.routes, fifth) @?= ([1 .. 5], Just 5)
            length changes @?= 5
            map (.routes.patches) (take 1 (reverse changes)) @?= [Map.singleton "A" (Map.singleton "points" (toJSON [1 .. 5 :: Int]))]
            drawn.camera @?= (fresh Map.empty).camera
            -- END stays in sight, and a swipe down goes on to it, up back from it.
            drawn.scrolled @?= 2 * 56
            row <- labelOf drawn "W04"
            let (back, _) = after (dragged row (-300) <> [Framed (1.5 + n / 60) | n <- [1 .. 200]]) drawn
                (on, _) = after (dragged row{y = row.y - 56} 90 <> [Framed (1.5 + n / 60) | n <- [1 .. 200]]) back
            (back.scrolled, back.hand, on.scrolled) @?= (0, Idle, 56)
            looking <- press' "DRAW" back
            picked' <- press' "W02" looking
            fmap (take 1 . map (Text.take 6)) (screen picked').review @?= Just ["W02 WP"]
            -- ADD brings END into sight where it was next.
            (.scrolled) <$> press' "ADD" on >>= (@?= 2 * 56)
            (.scrolled) <$> press' "ADD" back >>= (@?= 0)
            -- POINT opens on where navigation heads.
            toThird <- press' "W03" =<< press' "DIR" back
            toThird.plan.navigation @?= setOut{leg = 2}
            open <- press' "POINT" toThird
            (reviewed =<< pointPageIn open.mode) @?= Just 3

            gone <- press' "YES" =<< press' "DEL" open
            theRoute gone.plan.routes @?= [1, 2, 4, 5]
        , testCase "RT MENU rolls sideways by columns, and has the map show the route that is current" $ do
            let points = Map.fromList [(n, object ["lat" .= (60 + fromIntegral n :: Double), "lon" .= (24 :: Double)]) | n <- [1 .. 3 :: Int]]
                stored = Map.fromList [("A", object ["points" .= [1, 2 :: Int]]), ("F", object ["points" .= [3 :: Int]])]
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) points stored)
                press' label now = (\at -> fst (after (tap at) now)) <$> labelOf now label
                frames = [Framed (1.5 + n / 60) | n <- [1 .. 200]]
                swiped by now at = fst (after ([touch 1 (Landed 0) at] <> [touch (1 + n / 100) Moved at{x = at.x + by * n / 10} | n <- [1 .. 10]] <> [touch 1.5 (Lifted 0) at{x = at.x + by}] <> frames) now)
                pitch = 411.4 / 5.8
            menu <- press' "RT MENU" =<< press' "ROUTE" state
            assertBool "between them" (abs ((sight menu).center.lon - 24) < 1 && (sight menu).zoom < 10)
            menu.camera @?= state.camera
            first <- labelOf menu "C"
            let rolled = swiped (-160) menu first
            (rolled.hand, round (rolled.scrolled / pitch * 1000)) @?= (Idle, 2000 :: Int)
            current <- press' "F" rolled
            current.plan.routes.current @?= "F"
            (sight current).zoom @?= 16
            (swiped 300 rolled first).scrolled @?= 0
            back <- press' "RT MENU" current
            (sight back, back.scrolled) @?= (state.camera, 0)
            empty' <- press' "B" menu
            sight empty' @?= state.camera
        , testCase "a route that was saved is there again, with where navigation was" $ do
            let points = Map.fromList [(n, object ["lat" .= (68 + fromIntegral n / 10 :: Double), "lon" .= (24 :: Double)]) | n <- [1 .. 3 :: Int]]
                settings = Map.fromList [("currentRoute", toJSON ("C" :: Text)), ("navigation", object ["leg" .= (1 :: Int)])]
                state = started noon True (settingsFrom settings) points (Map.fromList [("C", object ["points" .= [3, 1 :: Int]]), ("D", object ["points" .= ("lost" :: Text)])])
            (state.plan.routes.current, theRoute state.plan.routes, state.plan.navigation) @?= ("C", [3, 1], setOut{leg = 1})
            Map.lookup "D" state.plan.routes.sequences @?= Just []
            state.routesNotUnderstood @?= Set.singleton "D"
            snd (step (fst (step state (Resized Size{width = 411.4, height = 866.3}))) WentAway) @?= []
        , testCase "a route that can't be read is left alone: nothing edits it, or empties it" $ do
            let (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) Map.empty (Map.singleton "A" (object ["points" .= ("later" :: Text)])))
                press' label now = (\at -> fst (after (tap at) now)) <$> labelOf now label
            route <- press' "ROUTE" state
            for_ ["ADD", "DRAW", "DEL"] $ \label -> press' label route >>= \tried -> tried.mode @?= route.mode
            asked <- press' "A" =<< press' "DELETE" =<< press' "RT MENU" route
            (\tried -> tried.mode) <$> press' "YES" asked >>= (@?= asked.mode)
            drawing <- press' "DRAW" =<< press' "RT MENU" =<< press' "B" =<< press' "RT MENU" route
            theRoute (fst (after (tap clear) drawing)).plan.routes @?= [1]
        , testCase "walking the route takes navigation along it, which is saved, and tells how far the next point is" $ do
            let points = Map.fromList [(n, object ["lat" .= (68 + fromIntegral n / 100 :: Double), "lon" .= (24 :: Double)]) | n <- [1 .. 3 :: Int]]
                settings = settingsFrom (Map.singleton "waypointData" (toJSON ("shown" :: Text)))
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True settings points (Map.singleton "A" (object ["points" .= [1, 2, 3 :: Int]])))
                -- North at 3.6 km/h, from a kilometer before the first point.
                walk from to = [Reported (fixed t Place{lat = 68.001 + t / 1000 / 111.195, lon = 24}) | t <- [from .. to]]
                (begun, first) = after (walk 1 20) state
                (on, saved) = after (walk 21 1200) begun
            (screen state).ahead @?= Just Ahead{name = "W01", distance = Nothing, speed = Nothing, time = Nothing}
            (screen state).heading @?= Nothing
            -- Where the way to the first point starts.
            map Map.keys first @?= [["navigation"]]
            begun.plan.navigation.leg @?= 0
            assertBool (show (screen begun).ahead) $ case (screen begun).ahead of
                Just Ahead{name = "W01", distance = Just km, speed = Just speed, time = Just time} ->
                    abs (km - 0.98075) < 0.001 && abs (speed - 3.6) < 0.01 && abs (time - 981) < 3
                _ -> False
            (screen begun).heading @?= Just "347"
            on.plan.navigation @?= setOut{leg = 1}
            map Map.keys saved @?= [["navigation"]]
            ((.name) <$> (screen on).ahead) @?= Just "W02"
            hidden <- (\at -> fst (after (tap at) on)) <$> labelOf on "UTIL"
            (screen hidden).ahead @?= Nothing
            (screen (fst (step on (Ticked 1300 noon)))).positionFreshness @?= Stale
        , testCase "a point whose type isn't understood keeps it: TYPE> is off limits" $ do
            let points = Map.singleton 1 (object ["lat" .= (68 :: Double), "lon" .= (24 :: Double), "type" .= ("shelter" :: Text)])
                (state, _) = after [Resized Size{width = 411.4, height = 866.3}] (started noon True (settingsFrom Map.empty) points Map.empty)
                press' label now = (\at -> fst (after (tap at) now)) <$> labelOf now label
            editing <- press' "EDIT" =<< press' "POINT" state
            tried <- press' "TYPE>" editing
            tried.mode @?= editing.mode
        , testCase "a touch that Android takes back presses nothing" $ do
            nUp <- labelOf (fresh Map.empty) "N-UP"
            let (state, _) = after [touch 1 (Landed 0) nUp, touch 1.1 Cancelled nUp, touch 1.2 (Lifted 0) nUp] (fresh Map.empty)
            (mapOf state.mode).orientation @?= NorthUp
        ]
    where
        within' :: String -> (Double, Double) -> Double -> Property
        within' what (low, high) value = counterexample (what <> " " <> show value) (value >= low && value <= high)
