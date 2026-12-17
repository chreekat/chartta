module Chartta.Map.RouteMarksTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Map.RouteMarks
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, assertFailure, testCase, (@?=))

closeTo :: Double -> Double -> Double -> Bool
closeTo expected tolerance actual = abs (actual - expected) <= tolerance

tests :: TestTree
tests =
    testGroup
        "Map.RouteMarks"
        [ testCase "the route is drawn at full intensity, or partial while a direct route takes the full" $ do
            routeIntensity Nothing @?= Full
            routeIntensity (Just 3) @?= Partial
        , testCase "each leg has a chevron halfway along it, pointing from its start to its end" $ do
            let a = Place{lat = 68, lon = 24}
                north = Place{lat = 68.1, lon = 24}
                east = Place{lat = 68.1, lon = 24.3}
            case legChevrons [a, north, east, north] of
                [first, second, third] -> do
                    assertBool "north" (closeTo 0 1e-9 first.heading)
                    assertBool "east" (closeTo (pi / 2) 1e-9 second.heading)
                    assertBool "west" (closeTo (-pi / 2) 1e-9 third.heading)
                    assertBool "halfway east" (closeTo 24.15 1e-9 second.at.lon)
                    assertBool "level" (closeTo 68.1 1e-9 second.at.lat)
                    -- Halfway on the map, a little north of halfway in latitude.
                    assertBool "north of halfway" (first.at.lat > 68.05)
                    assertBool "only a little" (first.at.lat < 68.051)
                chevrons -> assertFailure ("three chevrons, not " <> show (length chevrons))
            legChevrons [a] @?= []
        ]
