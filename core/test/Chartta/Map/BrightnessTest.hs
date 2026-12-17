module Chartta.Map.BrightnessTest (tests) where

import Chartta.Map.Brightness
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

tests :: TestTree
tests =
    testGroup
        "Map.Brightness"
        [ testCase "a change is a fraction of the range from the dimmest to full, and brightness stays within it" $ do
            assertBool "a quarter of the range" (abs (adjustBrightness 0.6 0.25 - 0.8) <= 1e-9)
            adjustBrightness 0.95 0.1 @?= 1
            adjustBrightness (minBrightness + 0.05) (-0.1) @?= minBrightness
        ]
