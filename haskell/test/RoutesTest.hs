module RoutesTest (tests, planOf) where

import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (NonNegative (..), Property, conjoin, counterexample, property, testProperty, (===))

import Chartta.Camera (Place (..))
import Chartta.Course
import Chartta.Look (black)
import Chartta.Points (PointType (Plain), Waypoint (..))
import Chartta.Routes

-- | With the points 1 to 4 going north, this route, and navigation there.
planOf :: [Int] -> Navigation -> Plan
planOf route navigation =
    Plan
        { points = Map.fromList [(index, Waypoint{place = at index, label = Nothing, kind = Plain}) | index <- [1 .. 4]]
        , routes = noRoutes{sequences = Map.insert "A" route noRoutes.sequences}
        , navigation
        }

at :: Int -> Place
at index = Place{lat = 68 + fromIntegral (index - 1) / 10, lon = 24}

tests :: TestTree
tests =
    testGroup
        "Routes"
        [ testCase "navigation heads to the route's next point or a direct route's, and nowhere past the end" $ do
            let heads route = destination . planOf route
            heads [1, 2, 3] setOut @?= Just 1
            heads [1, 2, 3] setOut{leg = 2} @?= Just 3
            heads [1, 2, 3] setOut{leg = 3} @?= Nothing
            heads [1, 2, 3] setOut{leg = 1, direct = Just 4} @?= Just 4
            heads [] setOut @?= Nothing
            heads [9] setOut @?= Nothing
        , testCase "the way to a point runs along the route, ahead or back; off the route it is straight" $ do
            let on route leg = via (planOf route setOut{leg})
            on [1, 2, 3] 0 3 @?= [at 1, at 2]
            on [1, 2, 3] 1 2 @?= []
            on [1, 2, 3] 2 1 @?= [at 2]
            on [1, 2, 3] 2 2 @?= []
            on [1, 2, 3] 3 1 @?= [at 3, at 2]
            on [1, 2, 3] 0 4 @?= []
            via (planOf [1, 2, 3] setOut{direct = Just 4}) 3 @?= []
        , testCase "a point that the route visits twice is the one ahead, or else the nearest behind" $ do
            let on leg = via (planOf [1, 2, 3, 1, 4] setOut{leg}) 1
            on 2 @?= [at 3]
            on 1 @?= [at 2, at 3]
            on 5 @?= [at 4]
        , testProperty "edits keep navigation on the point it heads to, or go to the next if that is gone" keepsHeading
        , testCase "a point put in on the way to the next is next, one behind it isn't" $ do
            let put place = insertAt place 4 (planOf [1, 2, 3] setOut{leg = 1})
            (theRoute (put 1).routes, destination (put 1)) @?= ([1, 4, 2, 3], Just 4)
            (theRoute (put 0).routes, destination (put 0)) @?= ([4, 1, 2, 3], Just 2)
            (theRoute (put 3).routes, destination (put 3)) @?= ([1, 2, 3, 4], Just 2)
        , testCase "a deleted point leaves every route, and a direct route to it ends" $ do
            let plan = planOf [1, 2, 1, 3] setOut{leg = 3, direct = Just 1, origin = Just (at 4)}
                other = plan{routes = plan.routes{sequences = Map.insert "E" [2, 1] plan.routes.sequences}}
                after = withPoints (Map.delete 1 plan.points) other
            theRoute after.routes @?= [2, 3]
            Map.lookup "E" after.routes.sequences @?= Just [2]
            after.navigation @?= setOut{leg = 1}
            (withPoints (Map.delete 2 plan.points) plan).navigation @?= plan.navigation{leg = 2}
        , testCase "DIR goes on along the route from a point on it, and else straight to it" $ do
            let plan = planOf [1, 2, 3] setOut{leg = 2, origin = Just (at 1)}
            (directTo 2 plan).navigation @?= setOut{leg = 1}
            (directTo 4 plan).navigation @?= setOut{leg = 2, direct = Just 4}
        , testCase "a chevron points along each leg from its middle on the map" $ do
            let place lat lon = Place{lat, lon}
                rounded it = map (\value -> fromIntegral (round (value * 1e6) :: Int) / 1e6) [it.at.lat, it.at.lon, it.heading] :: [Double]
            map rounded (chevrons [place (-10) 24, place 10 24, place 10 26]) @?= [[0, 24, 0], [10, 25, 90]]
        , testCase "a direct route starts where the phone is, once that is known" $ do
            let plan = planOf [1, 2] setOut{direct = Just 4}
            course black Nothing plan @?= Course{ink = black, line = [at 1, at 2], target = Just (at 4), from = Nothing}
            (course black (Just (at 3)) plan).from @?= Just (at 3)
            (course black (Just (at 3)) (planOf [1, 2] setOut)).from @?= Nothing
        ]

keepsHeading :: [NonNegative Int] -> NonNegative Int -> NonNegative Int -> Property
keepsHeading points (NonNegative leg') (NonNegative place) =
    counterexample (show (route, leg)) . conjoin $
        [ destination (removeAt place plan) === if place == leg then next 1 else next 0
        , destination (removePoint 1 plan) === foldr (const . Just) Nothing (filter (/= 1) (drop leg route))
        , if place == leg then property True else destination (insertAt (min place (length route)) 4 plan) === (if min place (length route) == leg then Just 4 else next 0)
        , (if leg < length route then id else const (property True)) $ destination (append 4 plan) === next 0
        ]
    where
        route = [index `mod` 3 + 1 | NonNegative index <- points]
        leg = min leg' (length route)
        plan = planOf route setOut{leg}
        next past = foldr (const . Just) Nothing (drop (leg + past) route)
