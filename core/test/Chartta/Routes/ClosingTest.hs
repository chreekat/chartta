module Chartta.Routes.ClosingTest (tests) where

import Chartta.Routes.Closing
import Data.Time (UTCTime (..), addUTCTime, diffUTCTime, fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (testProperty, (.&&.), (===))

closeTo :: Double -> Double -> Maybe Double -> Bool
closeTo expected tolerance = any (\actual -> abs (actual - expected) <= tolerance)

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 10) (12 * 3600)

at :: Int -> UTCTime
at seconds = addUTCTime (fromIntegral seconds) t0

-- | The distances after one more each second, closing at a steady speed.
walk
    :: Closing
    -> Int
    -- ^ The second of the first distance.
    -> Int
    -- ^ How many seconds.
    -> Double
    -- ^ The first distance, in kilometers.
    -> Double
    -- ^ The closing speed, in km/h.
    -> Int
    -- ^ The destination.
    -> Closing
walk closing from seconds startKm kmh destination =
    foldl' step closing [0 .. seconds - 1]
  where
    step c s = closingAfter c (Just destination) (at (from + s)) (startKm - kmh * fromIntegral s / 3600)

tests :: TestTree
tests =
    testGroup
        "Routes.Closing"
        [ testCase "the closing speed is how fast the distance to the destination shrinks, over the last few minutes" $
            assertBool "speed" (closeTo 4 1e-6 (closingSpeed (walk initialClosing 0 120 5 4 1)))
        , testCase "a closing speed needs 15 s of distances" $ do
            let short = walk initialClosing 0 10 5 4 1
            closingSpeed short @?= Nothing
            let enough = walk short 10 10 (5 - 4 * 10 / 3600) 4 1
            assertBool "speed" (closeTo 4 1e-6 (closingSpeed enough))
            closingSpeed initialClosing @?= Nothing
        , testCase "only the last five minutes count" $ do
            let slow = walk initialClosing 0 600 5 2 1
                fast = walk slow 600 300 (5 - 2 * 600 / 3600) 5 1
            assertBool "speed" (closeTo 5 0.05 (closingSpeed fast))
        , testCase "jitter averages out" $ do
            let -- 10 m of jitter, alternating.
                jitter s = if even s then 0.01 else -0.01
                step c s = closingAfter c (Just 1) (at s) (5 - 4 * fromIntegral s / 3600 + jitter s)
            assertBool "speed" (closeTo 4 0.1 (closingSpeed (foldl' step initialClosing [0 .. 299 :: Int])))
        , testCase
            "a new destination starts the distances over, keeping the last closing speed until they span a minute"
            $ do
                let c = walk initialClosing 0 120 5 4 1
                    next = closingAfter c (Just 2) (at 120) 3
                next.destination @?= Just 2
                assertBool "carried" (closeTo 4 1e-6 (closingSpeed next))
                let settled = walk next 120 120 3 2 2
                assertBool "settled" (closeTo 2 1e-6 (closingSpeed settled))
        , testCase
            ( "ETE is the distance at the closing speed, none when barely closing, moving away, or more than ten "
                <> "hours off"
            )
            $ do
                ete 2 (Just 4) @?= Just (30 * 60)
                ete 2 Nothing @?= Nothing
                ete 2 (Just 0.4) @?= Nothing
                ete 2 (Just (-3)) @?= Nothing
                ete 50 (Just 4) @?= Nothing
        , testCase "ETE reads as HH:MM from five minutes on, M:SS under five" $ do
            eteText (1 * 3600 + 5 * 60 + 40) @?= "01:05"
            eteText (5 * 60) @?= "00:05"
            eteText (4 * 60 + 59) @?= "4:59"
            eteText 7 @?= "0:07"
        , testProperty "the distances kept run forward in time, within the window before the last" $
            \(fixes :: [(Int, Double)]) ->
                let step c (seconds, km) = closingAfter c (Just 1) (at seconds) km
                    times = map fst (foldl' step initialClosing fixes).samples
                in and (zipWith (<) times (drop 1 times))
                    .&&. all (\t -> diffUTCTime (last times) t <= closingWindow) times
                    .&&. (null times === null fixes)
        ]
