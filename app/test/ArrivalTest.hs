module ArrivalTest (tests) where

import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (choose, conjoin, forAll, testProperty, (===))

import Chartta.Arrival
import Chartta.Camera (Place (..))
import Chartta.Points (PointType (Plain), Waypoint (..))
import Chartta.Routes

-- | So many meters east and north of the first point.
m :: Double -> Double -> Place
m east north = Place{lat = 68 + north / 1000 / 111.32, lon = 24 + east / 1000 / (111.32 * cos (68 * pi / 180))}

-- | A route north, a kilometer to each point, whose last leg goes east.
plan :: Navigation -> Plan
plan navigation =
    Plan
        { points =
            Map.fromList
                [ (index, Waypoint{place, label = Nothing, kind = Plain})
                | (index, place) <- [(1, m 0 0), (2, m 0 1000), (3, m 0 2000), (4, m 1000 2000), (5, m 500 1000)]
                ]
        , routes = noRoutes{sequences = Map.insert "A" [1, 2, 3, 4] noRoutes.sequences}
        , navigation
        }

tests :: TestTree
tests =
    testGroup
        "Arrival"
        [ testCase "a point is passed beside it, within 150 m, and in the way's direction" $ do
            from 1 (m 140 990) (m 140 1010) @?= setOut{leg = 2}
            from 1 (m (-140) 990) (m (-140) 1010) @?= setOut{leg = 2}
            from 1 (m 170 990) (m 170 1010) @?= setOut{leg = 1}
            from 1 (m 80 1010) (m 80 990) @?= setOut{leg = 1}
        , testCase "30 m from a point is there past it, not before" $ do
            from 1 (m 0 970) (m 0 985) @?= setOut{leg = 1}
            from 1 (m 5 1030) (m 5 1015) @?= setOut{leg = 2}
            from 1 (m 5 1050) (m 5 1035) @?= setOut{leg = 1}
        , testCase "on the inside of a turn, the line that halves it is enough; on the outside it isn't" $ do
            from 2 (m 30 1930) (m 60 1960) @?= setOut{leg = 3}
            from 2 (m (-30) 1930) (m (-60) 1960) @?= setOut{leg = 2}
            from 2 (m (-60) 1960) (m (-60) 2010) @?= setOut{leg = 3}
        , testProperty "the last point is never passed, nor one off the route" $
            forAll ((,) <$> near <*> near) $ \(a, b) -> forAll ((,) <$> near <*> near) $ \(c, d) ->
                conjoin
                    [ from 3 (m (1000 + a) (2000 + b)) (m (1000 + c) (2000 + d)) === setOut{leg = 3}
                    , let direct = setOut{leg = 1, direct = Just 5, origin = Just (m 0 0)}
                       in arrive (Just (m (500 + a) (1000 + b))) (m (500 + c) (1000 + d)) (plan direct) === direct
                    ]
        , testCase "without a way in, the first place starts one, even beside the point" $ do
            arrive Nothing (m 0 20) (plan setOut) @?= setOut{origin = Just (m 0 20)}
            arrive (Just (m 0 (-10))) (m 0 20) (plan setOut) @?= setOut{origin = Just (m 0 20)}
        , testCase "a direct route is passed across the way from where it began, and the route goes on from there" $ do
            let direct = setOut{direct = Just 2, origin = Just (m 1000 1000)}
            arrive Nothing (m 1000 1000) (plan direct{origin = Nothing}) @?= direct
            arrive (Just (m 10 920)) (m (-10) 920) (plan direct) @?= setOut{leg = 2}
        , testCase "with nowhere to go, nothing changes" $
            arrive Nothing (m 0 0) (plan setOut{leg = 4}) @?= setOut{leg = 4}
        ]
    where
        from leg before here = arrive (Just before) here (plan setOut{leg})
        near = choose (-200, 200)
