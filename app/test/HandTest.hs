module HandTest (tests) where

import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (Positive (..), choose, conjoin, counterexample, forAll, testProperty, (===))

import CameraTest (pixel)
import Chartta.Camera
import Chartta.Hand
import Chartta.Mode (Orientation (..))

display :: Size
display = Size{width = 412, height = 800}

fingersAt :: [(Double, Double)] -> Map.Map Int Point
fingersAt places = Map.fromList (zip [0 ..] [Point{x, y} | (x, y) <- places])

at :: Double -> Change -> [(Double, Double)] -> Touch
at time change places = Touch{time, change, fingers = fingersAt places}

-- | The camera and the hold or glide after a gesture that begins with the
-- first of these touches.
gesture :: Orientation -> [Touch] -> (Either (Maybe Glide) Hold, Camera)
gesture = through drag

through
    :: (Size -> Orientation -> Touch -> Hold -> Camera -> (Either (Maybe Glide) Hold, Camera))
    -> Orientation
    -> [Touch]
    -> (Either (Maybe Glide) Hold, Camera)
through act orientation = \case
    first : rest -> foldl next (Right (grab first), beginning) rest
    [] -> (Left Nothing, beginning)
    where
        next (Right hold, camera) touch = act display orientation touch hold camera
        next ended _ = ended

tests :: TestTree
tests =
    testGroup
        "Hand"
        [ testCase "the map stays under a finger" $ do
            let (_, camera) = gesture NorthUp [at 0 (Landed 0) [(100, 100)], at 0.01 Moved [(110, 130)], at 0.02 Moved [(150, 90)]]
                there = pixel display camera beginning.center
            (round there.x, round there.y) @?= (256 :: Int, 390 :: Int)
        , testCase "a second finger landing or lifting doesn't move the map" $ do
            let two = [at 0 (Landed 0) [(100, 100)], at 0.1 (Landed 1) [(100, 100), (300, 500)]]
            snd (gesture Free two) @?= beginning
            snd (gesture Free (two <> [at 0.2 (Lifted 0) [(100, 100), (300, 500)]])) @?= beginning
        , testCase "a pinch zooms by a level when the fingers are twice as far apart, however slowly" $ do
            let slowly = [at n Moved [(200 - n, 400), (212 + n, 400)] | n <- [0 .. 6]]
                (_, camera) = gesture NorthUp ([at 0 (Landed 0) [(200, 400)], at 0 (Landed 1) [(200, 400), (212, 400)]] <> slowly)
            assertBool (show camera.zoom) (abs (camera.zoom - 11) < 1e-9)
        , testCase "a twist turns the map from 15 degrees on, and only when it is free" $ do
            let twisted degrees = [(206 + r * cos a, 400 + r * sin a) | r <- [-100, 100], let a = degrees * pi / 180]
                twist :: Orientation -> Double -> Int
                twist orientation to =
                    round (snd (gesture orientation ([at 0 (Landed 0) (take 1 (twisted 0)), at 0 (Landed 1) (twisted 0)] <> [at 0.1 Moved (twisted n) | n <- [0.5 .. to]]))).bearing
            twist Free 14.5 @?= 0
            twist Free 25.5 @?= 350
            twist NorthUp 25.5 @?= 0
        , testCase "a swipe glides on at the finger's speed" $
            case gesture NorthUp ([at 0 (Landed 0) [(0, 100)]] <> [at (n / 100) Moved [(10 * n, 100)] | n <- [1 .. 20]] <> [at 0.21 (Lifted 0) [(200, 100)]]) of
                (Left (Just glide), _) -> round glide.speed.x @?= (1000 :: Int)
                other -> fail (show other)
        , testCase "a finger that stopped before it lifted leaves the map still" $
            fst (gesture NorthUp ([at 0 (Landed 0) [(0, 100)]] <> [at (n / 100) Moved [(10 * n, 100)] | n <- [1 .. 20]] <> [at 0.3 (Lifted 0) [(200, 100)]]))
                @?= Left Nothing
        , testCase "after a pinch, the last finger's lift leaves the map still" $
            fst (gesture NorthUp [at 0 (Landed 0) [(0, 0)], at 0 (Landed 1) [(0, 0), (100, 100)], at 0.01 (Lifted 1) [(0, 0), (100, 100)], at 0.01 (Lifted 0) [(0, 0)]])
                @?= Left Nothing
        , testProperty "a glide goes as far however often it is drawn" $ \(Positive frames) ->
            forAll (choose (200, 8000)) $ \speed ->
                let glide = Glide{since = 0, speed = Point{x = speed, y = 0}}
                    times = [0.3 * fromIntegral n / fromIntegral frames | n <- [1 .. frames :: Int]]
                    frame (gone, Just left) now = let (way, next) = glideOn now left in (gone + way.x, next)
                    frame ended _ = ended
                 in abs (fst (foldl frame (0, Just glide) times) - (fst (glideOn 0.3 glide)).x) < 1e-6 * speed
        , testProperty "a glide goes as far as it was to" $ \way ->
            let glide = glideOf 0 Point{x = 0, y = way} in counterexample (show glide) (abs ((reach glide).y - way) < 1e-6 * (1 + abs way))
        , testProperty "a latch is where it is however often it is drawn, and comes to rest"
            $ \(Positive frames) past speed ->
                let latch = Latch{since = 0, past, speed}
                    times = [fromIntegral n / fromIntegral (frames :: Int) * 0.2 | n <- [1 .. frames]]
                    frame (_, Just left) now = latchOn now left
                    frame ended _ = ended
                    near (a, _) (b, _) = abs (a - b) < 1
                 in conjoin
                        [ counterexample "drawn" (near (foldl frame (past, Just latch) times) (latchOn 0.2 latch))
                        , counterexample "at rest" (latchOn 3 latch === (0, Nothing))
                        ]
        , testCase "a list that comes in fast goes over its row, and back" $
            assertBool "past" (fst (latchOn 0.05 Latch{since = 0, past = 0, speed = 500}) > 5)
        , testCase "a glide ends" $ snd (glideOn 1.2 Glide{since = 0, speed = Point{x = 2580, y = 0}}) @?= Nothing
        , testCase "an event is read as Overlay.java writes it" $ do
            touchFrom [5, 7, 1.5, 3, 10, 20, 7, 30, 40]
                @?= Just Touch{time = 1.5, change = Landed 7, fingers = Map.fromList [(3, Point{x = 10, y = 20}), (7, Point{x = 30, y = 40})]}
            touchFrom [2, 0, 1.5, 3, 10] @?= Nothing
        , testCase "a map that keeps its center turns with one finger, scales with two, and goes nowhere" $ do
            -- A quarter around the center, which is at 206, 400.
            let quarter = [at 0 (Landed 0) [(206, 200)], at 0.1 Moved [(406, 400)]]
                bearingAfter orientation = (snd (through wheel orientation quarter)).bearing
            round (bearingAfter Free) @?= (270 :: Int)
            bearingAfter NorthUp @?= 0
            let pinch = [at 0 (Landed 0) [(150, 400)], at 0 (Landed 1) [(150, 400), (250, 400)], at 0.1 Moved [(100, 400), (300, 400)]]
                (_, pinched) = through wheel NorthUp pinch
            pinched @?= beginning{zoom = beginning.zoom + 1}
            fst (through wheel Free (quarter <> [at 0.11 (Lifted 0) [(410, 420)]])) @?= Left Nothing
        ]
