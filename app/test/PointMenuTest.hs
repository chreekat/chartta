module PointMenuTest (tests) where

import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

import Chartta.Camera (Place (..))
import Chartta.PointMenu
import Chartta.Points

numbered :: Int -> Points
numbered count =
    Map.fromList
        [ (index, Waypoint{place = Place{lat = 68 + fromIntegral index / 100, lon = 24}, label = Nothing, kind = Plain})
        | index <- [1 .. count]
        ]

listed :: Maybe Int -> Double -> Points -> Listing
listed = listing (\_ _ -> ["A", "B", "C"])

tests :: TestTree
tests =
    testGroup
        "PointMenu"
        [ testCase "a row has a point's number, type, label and place in columns, by number" $
            [ (row.index, row.lines)
            | row <-
                ( listed
                    Nothing
                    0
                    ( Map.fromList
                        [ (2, Waypoint{place = Place{lat = 68.17315, lon = 24.0921}, label = Just "LUNCHBOX", kind = NightStop})
                        , (1, Waypoint{place = Place{lat = 68, lon = 24}, label = Nothing, kind = Plain})
                        ]
                    )
                ).rows
            ]
                @?= [ (1, ["W01 WP          N68 0.00 E024 0.00"])
                    , (2, ["W02 NS LUNCHBOX N68 10.39 E024 5.53"])
                    ]
        , testCase "an expanded row, one at a time, has what a review says" $
            [(row.lines, row.expanded) | row <- take 3 (listed (Just 2) 0 (numbered 3)).rows]
                @?= [(["W01 WP          N68 0.60 E024 0.00"], False), (["A", "B", "C"], True), (["W03 WP          N68 1.80 E024 0.00"], False)]
        , testCase "the page is that of the first row" $
            [(it.page, it.pages) | (scrolled, count) <- [(0, 8), (1, 8), (6, 8), (0, 0), (0, 6)], let it = listed Nothing scrolled (numbered count)]
                @?= [(1, 2), (1, 2), (2, 2), (1, 1), (1, 1)]
        , testCase "the arrows go to where a page starts, from wherever a swipe left the list, and not past the ends" $ do
            map (nextPage rowsShown (lastStart 14)) [0, 1, 6, 11, 12] @?= [6, 6, 12, 12, 12]
            map (pageBefore rowsShown) [0, 1, 6, 7, 12] @?= [0, 0, 0, 6, 6]
            map (\points -> nextPage rowsShown (lastStart points) 0) [0, 6, 7] @?= [0, 0, 6]
        ]
