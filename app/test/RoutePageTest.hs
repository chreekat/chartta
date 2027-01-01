module RoutePageTest (tests) where

import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

import Chartta.Camera (Place (..))
import Chartta.PointPage (Asking (..))
import Chartta.Points (Waypoint (..))
import Chartta.RoutePage
import Chartta.Routes
import RoutesTest (planOf)

type Both = (Plan, RoutePage)

tests :: TestTree
tests =
    testGroup
        "RoutePage"
        [ testCase "a tap reviews a point of the route, or a direct route's, and another tap or one beside ends it" $ do
            let (_, on) = tap 1 start
                direct = (planOf [1, 2, 3] setOut{direct = Just 4}, routePage)
            on.picked @?= Just 1
            (snd (tap 2 (tap 1 start))).picked @?= Just 2
            (snd (tap 1 (tap 1 start))).picked @?= Nothing
            (snd (beside (tap 1 start))).picked @?= Nothing
            (snd (tap 4 start)).picked @?= Nothing
            (snd (tap 4 direct)).picked @?= Just 4
            (snd (pressRoute (PressRow 1) start)).picked @?= Just 2
            snd (pressRoute (PressRow 3) start) @?= routePage
        , testCase "ADD takes a point off the route, by tap or by number, and puts it where a row is pressed" $ do
            let adding = pressRoute ToggleAdding (tap 1 start)
                chosen = tap 4 adding
                asking = pressRoute ToggleNaming adding
                named text = entered text (fst asking) (snd asking)
            snd adding @?= RoutePage{format = Adding Quiet, picked = Nothing}
            snd (tap 1 adding) @?= snd adding
            snd chosen @?= RoutePage{format = Adding Quiet, picked = Just 4}
            named "w4" @?= Just (snd chosen)
            named "W01" @?= Just (snd adding)
            (theRoute (fst (pressRoute (PressRow 3) chosen)).routes, snd (pressRoute (PressRow 3) chosen))
                @?= ([1, 2, 3, 4], snd adding)
            theRoute (fst (pressRoute (PressRow 1) chosen)).routes @?= [1, 4, 2, 3]
            pressRoute (PressRow 1) adding @?= adding
            snd (pressRoute ToggleAdding chosen) @?= routePage
        , testCase "DRAW puts the point touched, or a new one, at the route's end" $ do
            let drawing = pressRoute ToggleDrawing (tap 1 start)
                (plan, page) = beside (tap 1 drawing)
            snd drawing @?= RoutePage{format = Drawing, picked = Nothing}
            page @?= snd drawing
            theRoute plan.routes @?= [1, 2, 3, 1, 5]
            fmap (.place) (Map.lookup 5 plan.points) @?= Just there
            tap 3 drawing @?= drawing
        , testCase "DEL takes out one visit by its row, and all by the map" $ do
            let looping = (planOf [1, 2, 1, 3] setOut, routePage)
                (plan, page) = pressRoute (PressRow 2) (pressRoute ToggleRemoving looping)
            (theRoute plan.routes, page.format) @?= ([1, 2, 3], Removing)
            theRoute (fst (tap 1 (pressRoute ToggleRemoving looping))).routes @?= [2, 3]
            beside (pressRoute ToggleRemoving looping) @?= pressRoute ToggleRemoving looping
        , testCase "DIR sends navigation to the next point chosen, and is over then" $ do
            let directing = pressRoute ToggleDirecting start
                (plan, page) = tap 4 directing
            (plan.navigation, page.format) @?= (setOut{direct = Just 4}, Reviewing)
            (fst (pressRoute (PressRow 2) directing)).navigation @?= setOut{leg = 2}
            (snd (beside directing)).format @?= Directing
        , testCase "the window has the route up to its END, which can be pressed only to put a point there" $ do
            let rowsOf scrolled (plan, page) = [(row.place, row.text, row.chosen, row.next, row.live) | row <- (window scrolled plan page).rows]
            rowsOf 0 (tap 2 start)
                @?= [(0, "W01", False, True, True), (1, "W02", True, False, True), (2, "W03", False, False, True), (3, "END", False, False, False)]
            drop 3 (rowsOf 0 (tap 4 (pressRoute ToggleAdding start))) @?= [(3, "END", False, False, True)]
            map (\(place, _, _, _, _) -> place) (rowsOf 1.5 (planOf [1, 2, 3, 1, 2, 3] setOut, routePage)) @?= [1 .. 5]
            [text | (_, text, _, True, _) <- rowsOf 0 (planOf [1, 2, 3] setOut{leg = 1, direct = Just 3}, routePage)] @?= ["W03" :: Text]
            map (\route -> lastStart (planOf route setOut)) [[], [1, 2, 3], [1, 2, 3, 1]] @?= [0, 0, 1]
        ]
    where
        start :: Both
        start = (planOf [1, 2, 3] setOut, routePage)
        there = Place{lat = 60, lon = 25}
        tap index = tapped there (Just index)
        beside = tapped there Nothing
