module Chartta.Ui.GridTest (tests) where

import Chartta.Ui.Grid
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

tests :: TestTree
tests =
    testGroup
        "Ui.Grid"
        [ testCase "three grid squares span the display's narrow side" $ do
            gridSquare 390 800 @?= 130
            gridSquare 800 390 @?= 130
        , testCase "the grid status is the square's side in kilometers, or meters under one" $ do
            gridStatus 12.4 @?= "12KM"
            gridStatus 3.74 @?= "3.7KM"
            gridStatus 1 @?= "1.0KM"
            gridStatus 0.853 @?= "850M"
            gridStatus 0.04 @?= "40M"
        ]
