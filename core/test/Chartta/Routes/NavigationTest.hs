module Chartta.Routes.NavigationTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Points.Waypoint (PointType (..), Waypoint (..))
import Chartta.Routes.Navigation
import Data.Time (UTCTime (..), fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (NonNegative (..), testProperty, (===))

route :: [Int]
route = [1, 2, 3]

-- | Plain, unnamed waypoints at some places, numbered from 1.
numbered :: [Place] -> [Waypoint]
numbered places =
    [Waypoint{index, position, label = Nothing, pointType = PlainWaypoint} | (index, position) <- zip [1 ..] places]

places :: [Place]
places = [Place{lat, lon = 24} | lat <- [68.0, 68.1, 68.2, 68.3]]

waypoints :: [Waypoint]
waypoints = numbered places

-- | Where the waypoint of an index is.
at :: Int -> Place
at index = places !! (index - 1)

-- | About 22 m of latitude.
nearby :: Double
nearby = 0.0002

-- | Navigation on a leg of the route, with no direct route and no origin.
onLeg :: Int -> Navigation
onLeg leg = initialNavigation{leg}

tests :: TestTree
tests =
    testGroup
        "Routes.Navigation"
        [ testCase
            "navigation heads to the route's next point, or a direct route's, and nowhere past the route's end"
            $ do
                destination initialNavigation route @?= Just 1
                destination (onLeg 2) route @?= Just 3
                destination (onLeg 3) route @?= Nothing
                destination (onLeg 1){direct = Just 4} route @?= Just 4
                destination initialNavigation [] @?= Nothing
        , testCase
            ( "the way to a route point runs along the route: ahead, through the points before it; passed, back "
                <> "through the points passed since; off the route or under a direct route, it is straight"
            )
            $ do
                routeVia initialNavigation route waypoints 3 @?= [at 1, at 2]
                routeVia (onLeg 1) route waypoints 2 @?= []
                routeVia (onLeg 2) route waypoints 1 @?= [at 2]
                routeVia (onLeg 2) route waypoints 2 @?= []
                routeVia (onLeg 3) route waypoints 1 @?= [at 3, at 2]
                routeVia initialNavigation route waypoints 4 @?= []
                routeVia initialNavigation{direct = Just 4} route waypoints 3 @?= []
        , testCase
            "a point the route visits twice is reviewed at its visit ahead, else at its nearest visit passed"
            $ do
                let loop = [1, 2, 3, 1, 4]
                routeVia (onLeg 2) loop waypoints 1 @?= [at 3]
                routeVia (onLeg 1) loop waypoints 1 @?= [at 2, at 3]
                routeVia (onLeg 5) loop waypoints 1 @?= [at 4]
        , testCase "the first fix with no way in, even beside the point, only marks where the way in starts" $ do
            let near = Place{lat = (at 1).lat + nearby, lon = 24}
            arrive initialNavigation route waypoints Nothing near @?= initialNavigation{origin = Just near}
        , testCase
            ( "arriving at a direct route's point on the route ends the direct route, the route going on after "
                <> "it; off the route, it stays the destination"
            )
            $ do
                -- From the south, through the point.
                let south p degrees = Place{lat = p.lat - degrees, lon = p.lon}
                arrive
                    initialNavigation{direct = Just 2, origin = Just (south (at 2) 0.01)}
                    route
                    waypoints
                    (Just (south (at 2) nearby))
                    (at 2)
                    @?= onLeg 2
                let offRoute = Navigation{leg = 1, direct = Just 4, origin = Just (south (at 4) 0.01)}
                arrive offRoute route waypoints (Just (south (at 4) nearby)) (at 4) @?= offRoute
        , testCase
            ( "the command heading is the magnetic bearing to the destination, unknown without a position or a "
                <> "destination"
            )
            $ do
                let date = UTCTime (fromGregorian 2026 1 1) 0
                    heading = commandHeading initialNavigation route waypoints (Just (at 4)) date
                assertBool "heading" (any (\h -> abs (h - 166.76) <= 0.01) heading)
                commandHeading initialNavigation route waypoints Nothing date @?= Nothing
                commandHeading (onLeg 3) route waypoints (Just (at 4)) date @?= Nothing
        , testCase
            "a point inserted before the next route point keeps navigation on it; one inserted in its place comes next"
            $ do
                let next = (onLeg 2){direct = Just 4}
                afterInsert next 0 @?= (onLeg 3){direct = Just 4}
                afterInsert next 1 @?= (onLeg 3){direct = Just 4}
                afterInsert next 2 @?= next
                afterInsert next 3 @?= next
        , testCase
            ( "points removed before the next route point keep navigation on it; removing it makes the one after "
                <> "it next"
            )
            $ do
                let next = (onLeg 2){direct = Just 4}
                afterRemoval next [0] @?= (onLeg 1){direct = Just 4}
                afterRemoval next [0, 1] @?= initialNavigation{direct = Just 4}
                afterRemoval next [2] @?= next
                afterRemoval next [0, 3] @?= (onLeg 1){direct = Just 4}
        , testProperty "removing a point just inserted leaves navigation as it was" $
            \(NonNegative leg) (NonNegative position) ->
                afterRemoval (afterInsert (onLeg leg) position) [position] === onLeg leg
        , testGroup
            "passing a point"
            [ testCase "abeam, within 100 m, moves on" $
                arrive onLeg1 north points (Just (m 90 990)) (m 90 1010) @?= onLeg 2
            , testCase "abeam, further than 100 m, does not" $
                arrive onLeg1 north points (Just (m 120 990)) (m 120 1010) @?= onLeg1
            , testCase "within 20 m on the way in does not, as on the TSD" $
                arrive onLeg1 north points (Just (m 0 970)) (m 0 985) @?= onLeg1
            , testCase "within 20 m past the threshold does, rejoining from beyond" $ do
                arrive onLeg1 north points (Just (m 5 1030)) (m 5 1015) @?= onLeg 2
                arrive onLeg1 north points (Just (m 5 1040)) (m 5 1025) @?= onLeg1
            , testCase "the route's last point is never passed, staying the destination" $ do
                let onLast = onLeg 3
                -- Coming east through the fourth point.
                arrive onLast north points (Just (m 990 2000)) (m 1000 2000) @?= onLast
                arrive onLast north points (Just (m 1000 2000)) (m 1010 2000) @?= onLast
            , testCase "back across the threshold does not" $
                arrive onLeg1 north points (Just (m 80 1010)) (m 80 990) @?= onLeg1
            , testCase "inside a turn, across the bisector, moves on early" $
                -- The turn at the third point is to the right: the inside is south-east of it.
                arrive (onLeg 2) north points (Just (m 30 1930)) (m 60 1960) @?= onLeg 3
            , testCase "a direct route is passed abeam of the line from where navigation first had a fix for it" $ do
                let direct = initialNavigation{direct = Just 2}
                    started = arrive direct north points Nothing (m 1000 1000)
                started @?= direct{origin = Just (m 1000 1000)}
                -- South of the second point, coming west.
                arrive started north points (Just (m 10 920)) (m (-10) 920) @?= onLeg 2
            ]
        ]
  where
    -- Meters east and north of a base point, at the latitude the app is used at.
    m :: Double -> Double -> Place
    m east northing = Place{lat = 68 + northing / 1000 / 111.32, lon = 24 + east / 1000 / (111.32 * 0.374606593)}
    -- A route north, 1 km a leg, then east.
    points = numbered [m 0 0, m 0 1000, m 0 2000, m 1000 2000]
    north = [1, 2, 3, 4]
    onLeg1 = onLeg 1
