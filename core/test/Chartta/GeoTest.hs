module Chartta.GeoTest (tests) where

import Chartta.Geo
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

closeTo :: Double -> Double -> Double -> Bool
closeTo expected tolerance actual = abs (actual - expected) <= tolerance

tests :: TestTree
tests =
    testGroup
        "Geo"
        [ testCase "distance is great-circle, in kilometers" $ do
            let pallas = Place{lon = 24.1, lat = 68.0}
                north = Place{lon = 24.1, lat = 69.0}
            assertBool "one degree north" (closeTo 111.2 0.1 (distanceKm pallas north))
            distanceKm pallas pallas @?= 0
        , testCase "bearing is the initial great-circle bearing, in true degrees" $ do
            let origin = Place{lon = 0, lat = 0}
            bearingDegrees origin Place{lon = 0, lat = 1} @?= 0
            assertBool "east" (closeTo 90 1e-9 (bearingDegrees origin Place{lon = 1, lat = 0}))
            assertBool "west" (closeTo 270 1e-9 (bearingDegrees origin Place{lon = -1, lat = 0}))
            assertBool "south" (closeTo 180 1e-9 (bearingDegrees origin Place{lon = 0, lat = -1}))
        , testCase "a circle around a place keeps its radius all round, and closes" $ do
            let center = Place{lat = 68.0, lon = 24.1}
                ring = circleAround center 0.05 48
            assertBool "radius" (all (closeTo 0.05 0.0005 . distanceKm center) ring)
            take 1 ring @?= take 1 (reverse ring)
        ]
