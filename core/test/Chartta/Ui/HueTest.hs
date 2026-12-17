module Chartta.Ui.HueTest (tests) where

import Chartta.Ui.Hue
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

closeTo :: Double -> Double -> Double -> Bool
closeTo expected tolerance actual = abs (actual - expected) <= tolerance

tests :: TestTree
tests =
    testGroup
        "Ui.Hue"
        [ testCase "a change is a fraction of the whole wheel, wrapping around" $ do
            assertBool "a quarter" (closeTo 210 1e-9 (adjustHue 120 0.25))
            assertBool "past the top" (closeTo 26 1e-9 (adjustHue 350 0.1))
            assertBool "below zero" (closeTo 334 1e-9 (adjustHue 10 (-0.1)))
        , testCase "the chrome starts MPD green and keeps its saturation and lightness at every hue" $ do
            chromeInk initialHue @?= mpdGreen
            -- Red at the green's saturation and lightness: the green's channels, turned.
            chromeInk 0 @?= Ink{red = 0xFF, green = 0x33, blue = 0x33}
        ]
