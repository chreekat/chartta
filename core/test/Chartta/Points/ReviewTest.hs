module Chartta.Points.ReviewTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Points.Review
import Chartta.Points.Waypoint (PointType (..), Waypoint (..))
import Data.Text qualified as Text
import Data.Time (UTCTime (..), fromGregorian, hoursToTimeZone, utc)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (choose, forAllShrink, shrink, testProperty, (===))

date :: UTCTime
date = UTCTime (fromGregorian 2026 1 1) 0

waypoint :: Waypoint
waypoint = Waypoint{index = 1, position = Place{lon = 24.0921, lat = 68.17315}, label = Just "LUNCH", pointType = Rest}

tests :: TestTree
tests =
    testGroup
        "Points.Review"
        [ testGroup
            "the review window"
            [ testCase
                ( "shows index, type code, label, planned ETE and ETA, coordinates, magnetic bearing and distance, "
                    <> "in their columns, blank where data is not kept"
                )
                $ reviewLines utc waypoint (Just Place{lon = 24.0921, lat = 68.0921}) date
                    @?= [ "W01 BR LUNCH    ETE 02:15 ETA 02:15"
                        , "                     347°M   9.0 KM"
                        , "N68 10.39 E024 5.53                "
                        ]
            , testCase "writes the bearing in three digits" $ do
                let lines' = reviewLines utc waypoint (Just Place{lon = 24.0, lat = 68.0}) date
                map (Text.take 5 . Text.drop 21) (take 1 (drop 1 lines')) @?= ["358°M"]
            , testCase "leaves bearing, distance, ETE and ETA blank without a position" $
                map Text.stripEnd (take 2 (reviewLines utc waypoint Nothing date)) @?= ["W01 BR LUNCH", ""]
            , testCase
                "on the ROUTE sub-page, shows only the first line and the distance, ending where the full window's does"
                $ routeReviewLines utc waypoint (Just Place{lon = 24.0921, lat = 68.0921}) date []
                    @?= [ "W01 BR LUNCH    ETE 02:15 ETA 02:15"
                        , "                             9.0 KM"
                        , "                                   "
                        ]
            , testCase "on the ROUTE sub-page, measures distance and ETE through the places on the way" $ do
                let here = Just Place{lon = 24.0921, lat = 68.0921}
                    lines' = routeReviewLines utc waypoint here date [Place{lon = 24.0921, lat = 68.0}]
                    endings = zipWith Text.takeEnd [19, 8] lines'
                endings @?= ["ETE 07:22 ETA 07:22", " 29.5 KM"]
            , testCase "marks the southern and western hemispheres" $ do
                let south =
                        Waypoint
                            { index = 12
                            , position = Place{lon = -3.5, lat = -0.25}
                            , label = Nothing
                            , pointType = PlainWaypoint
                            }
                    lines' = map Text.stripEnd (reviewLines utc south Nothing date)
                drop 2 lines' @?= ["S00 15.00 W003 30.00"]
                take 1 lines' @?= ["W12 WP"]
            , testCase "reads the ETA on the zone's clock" $ do
                let lines' = reviewLines (hoursToTimeZone 2) waypoint (Just Place{lon = 24.0921, lat = 68.0921}) date
                map (Text.takeEnd 9) (take 1 lines') @?= ["ETA 04:15"]
            , testProperty "every line fills the window's width, wherever the phone is nearby" $
                forAllShrink
                    ((,) <$> choose (-1, 1) <*> choose (-1, 1))
                    (\(north, east) -> [(n, e) | (n, e) <- shrink (north, east), abs n <= 1, abs e <= 1])
                    $ \(north, east) ->
                        let here = Just Place{lon = 24.0921 + east, lat = 68.17315 + north}
                            lines' = reviewLines utc waypoint here date <> routeReviewLines utc waypoint here date []
                        in map Text.length lines' === replicate 6 35
            ]
        ]
