module RouteMenuTest (tests) where

import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (NonNegative (..), Property, choose, counterexample, forAll, testProperty, vectorOf, (===))

import Chartta.Camera (Camera (..), Place (..), Point (..), Size (..), onDisplay)
import Chartta.Drawing (Rect (..))
import Chartta.Preview (fitted)
import Chartta.RouteMenu
import Chartta.Routes
import RoutesTest (planOf)

tests :: TestTree
tests =
    testGroup
        "RouteMenu"
        [ testCase "NEW makes a route current and starts it, even the current one" $ do
            let going = planOf [1, 2] setOut{leg = 1, direct = Just 4, origin = Just here}
                (other, picking) = pressRoutes (PressColumn "D") (going, Following)
            (other.routes.current, theRoute other.routes, picking) @?= ("D", [], Following)
            other.navigation @?= setOut{origin = Just here}
            other.routes.sequences @?= going.routes.sequences
            (fst (pressRoutes (PressColumn "A") (going, Following))).navigation @?= setOut{origin = Just here}
        , testCase "DELETE asks of the route pressed; YES empties it, NO doesn't" $ do
            let plan = planOf [1, 2, 3] setOut{leg = 2, direct = Just 4}
                other = plan{routes = plan.routes{sequences = Map.insert "C" [3] plan.routes.sequences}}
                asking name = pressRoutes (PressColumn name) (pressRoutes PickToEmpty (other, Following))
                yes = pressRoutes EmptyRoute
            asking "C" @?= (other, Emptying (Just "C"))
            pressRoutes KeepRoute (asking "C") @?= (other, Following)
            let (left, picking) = yes (asking "C")
            (Map.lookup "C" left.routes.sequences, left.navigation, picking) @?= (Just [], plan.navigation, Following)
            let (gone, _) = yes (asking "A")
            (theRoute gone.routes, gone.navigation) @?= ([], setOut{direct = Just 4})
            yes (other, Emptying Nothing) @?= (other, Emptying Nothing)
        , testProperty "REVERSE ROUTE keeps navigation on its point, and twice changes nothing"
            $ \points (NonNegative some) ->
                let route = [mod index 3 + 1 | index <- points] :: [Int]
                    turned it = fst (pressRoutes ReverseRoute (it, Following))
                    plan = planOf route setOut{leg = some `mod` max 1 (length route)}
                 in (destination (turned plan), turned (turned plan)) === (destination plan, plan)
        , testCase "a column says how many points its route has and how long that is, the current one boxed" $ do
            let plan = planOf [1, 2] setOut
                shown scrolled picking = [(it.order, it.name, it.boxed, it.current, it.lines) | it <- (band scrolled picking plan).columns]
            take 2 (shown 0 Following) @?= [(0, "A", True, True, ["PTS", "2", "", "KM", "11.1"]), (1, "B", False, False, [])]
            [name | (_, name, True, _, _) <- shown 0 (Emptying (Just "C"))] @?= ["C"]
            [name | (_, name, _, _, _) <- shown 8 Following] @?= ["I", "J", "K", "L"]
            [(it.page, it.pages) | it <- [band at Following plan | at <- [0, 3, 4, 8]]] @?= [(1, 3), (1, 3), (2, 3), (3, 3)]
            [it.lines | it <- take 1 (band 0 Following (planOf [1] setOut)).columns] @?= [["PTS", "1", "", "M", "0"]]
        , testProperty "a preview has every mark in its window, and one of them close to its edge unless at zoom 16" inWindow
        ]
    where
        here = Place{lat = 67, lon = 24}

inWindow :: Property
inWindow =
    forAll (choose (1, 6) >>= \n -> vectorOf n (Place <$> choose (60, 70) <*> choose (20, 30))) $ \places ->
        case fitted size window [(place, around) | place <- places] of
            Nothing -> counterexample "nothing" False
            Just camera ->
                let at = onDisplay size camera <$> places
                    gaps =
                        [minimum ((.x) <$> at) - 40 - window.left, window.right - maximum ((.x) <$> at) - 10]
                            <> [minimum ((.y) <$> at) - 10 - window.top, window.bottom - maximum ((.y) <$> at) - 10]
                 in counterexample
                        (show (camera, gaps))
                        (minimum gaps > -0.01 && (camera.zoom == 16 || minimum gaps < 0.01))
    where
        size = Size{width = 412, height = 867}
        window = Rect{left = 20, top = 20, right = 391, bottom = 360}
        around = Rect{left = -40, top = -10, right = 10, bottom = 10}
