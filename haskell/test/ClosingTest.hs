module ClosingTest (tests) where

import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertBool, testCase, (@?=))

import Chartta.Camera (Place (..))
import Chartta.Closing
import Chartta.Review (eteText)

-- | A distance each second from a time on, for so many seconds, that starts at
-- this many kilometers and shrinks at this many km/h.
walk :: Place -> Double -> Int -> Double -> Double -> Closing -> Closing
walk place from seconds km speed closing =
    foldl (\now s -> closer place (from + s) (km - speed * s / 3600) now) closing (fromIntegral <$> [0 .. seconds - 1])

tests :: TestTree
tests =
    testGroup
        "Closing"
        [ testCase "the speed is how fast the distance shrinks" $
            closingSpeed (walk one 0 120 5 4 notClosing) `near` 4
        , testCase "it takes 15 s of distances" $ do
            closingSpeed notClosing @?= Nothing
            closingSpeed (walk one 0 10 5 4 notClosing) @?= Nothing
            closingSpeed (walk one 0 20 5 4 notClosing) `near` 4
        , testCase "only the last five minutes count, and no more is kept" $ do
            let closing = walk one 600 301 4 5 (walk one 0 600 5 2 notClosing)
            closingSpeed closing `near` 5
            length closing.samples @?= 301
        , testCase "jitter evens out" $ do
            let closing = foldl (\now s -> closer one s (5 - 4 * s / 3600 + (if even (round s :: Int) then 0.01 else -0.01)) now) notClosing [0 .. 299]
            assertBool (show (closingSpeed closing)) (maybe False (\speed -> abs (speed - 4) < 0.1) (closingSpeed closing))
        , testCase "another destination starts anew, with the last speed until its own is known" $ do
            let next = closer two 120 3 (walk one 0 120 5 4 notClosing)
            closingSpeed next `near` 4
            closingSpeed (walk two 121 120 3 2 next) `near'` 2
        , testCase "a position that comes late adds nothing" $ do
            let closing = walk one 0 20 5 4 notClosing
            closer one 19 1 closing @?= closing
        , testCase "the time left is told at half a km/h and more, and up to ten hours" $ do
            map (uncurry timeLeft) [(2, 4), (2, 0.4), (2, -3), (50, 4)] @?= [Just 1800, Nothing, Nothing, Nothing]
            map eteText [3940, 300, 299, 7] @?= ["01:05", "00:05", "4:59", "0:07"]
        ]
    where
        one = Place{lat = 68, lon = 24}
        two = Place{lat = 69, lon = 24}
        near = within 1e-6
        near' = within 0.05
        within :: Double -> Maybe Double -> Double -> Assertion
        within by speed wanted = assertBool (show speed) (maybe False (\it -> abs (it - wanted) < by) speed)
