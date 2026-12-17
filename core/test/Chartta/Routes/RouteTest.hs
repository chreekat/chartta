module Chartta.Routes.RouteTest (tests) where

import Chartta.Routes.Route
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
    testGroup
        "Routes.Route"
        [ testGroup
            "the routes"
            [ testCase "are twelve, named A to L, all empty, the first current" $ do
                let routes = initialRoutes
                routeNames @?= ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L"]
                routes.sequences @?= replicate 12 []
                routes.current @?= 0
                currentRoute routes @?= []
                currentName routes @?= "A"
            , testCase "an edit of the current route leaves the others" $ do
                let routes = withRoute (withSequence initialRoutes 1 [3]) [1, 2]
                currentRoute routes @?= [1, 2]
                take 1 (drop 1 routes.sequences) @?= [[3]]
            , testCase "a deleted waypoint leaves every route" $ do
                let routes = withSequence (withRoute initialRoutes [1, 2, 1]) 4 [2, 1]
                take 5 (leaving routes 1).sequences @?= [[2], [], [], [], [2]]
            ]
        , testCase "inserting puts the point at its position, later points after it" $ do
            insertIntoRoute [] 0 5 @?= [5]
            insertIntoRoute [1, 2] 2 5 @?= [1, 2, 5]
            insertIntoRoute [1, 2] 0 5 @?= [5, 1, 2]
            insertIntoRoute [1, 2] 1 5 @?= [1, 5, 2]
        , testCase "a waypoint left out of the route goes from every place in it" $
            leaveRoute [1, 2, 1, 3] 1 @?= [2, 3]
        , testProperty "a waypoint inserted anywhere and then left out leaves the route as without it" $
            \route position index ->
                leaveRoute (insertIntoRoute route position index) index === leaveRoute route index
        ]
