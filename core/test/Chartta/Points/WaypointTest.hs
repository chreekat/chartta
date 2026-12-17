module Chartta.Points.WaypointTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Points.Waypoint
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Positive (..), testProperty, (.&&.), (===))

here :: Place
here = Place{lon = 24.1, lat = 68.0}

-- | A plain, unnamed waypoint of an index.
numbered :: Int -> Waypoint
numbered index = Waypoint{index, position = here, label = Nothing, pointType = PlainWaypoint}

tests :: TestTree
tests =
    testGroup
        "Points.Waypoint"
        [ testCase "the first waypoint is W01, and later ones count up" $ do
            let first = addWaypoint [] here
                two = addWaypoint first here
            map indexText first @?= ["W01"]
            map indexText two @?= ["W01", "W02"]
            map (.position) (drop 1 two) @?= [here]
        , testCase "deleting a waypoint frees its index" $ do
            let left = deleteWaypoint [numbered 1, numbered 2] 1
            map indexText left @?= ["W02"]
            nextIndexText left @?= "W01"
        , testCase "a new waypoint takes the lowest free index" $
            nextIndexText [numbered 1, numbered 3] @?= "W02"
        , testCase "indexes past 99 keep counting" $
            nextIndexText (map numbered [1 .. 99]) @?= "W100"
        , testGroup
            "label"
            [ testCase "labels the waypoint; without it its number does, two digits, as on the TSD" $ do
                map mapText one @?= ["01"]
                map mapText (nameWaypoint one 1 "lunch") @?= ["LUNCH"]
            , testCase "is uppercase and at most 8 characters" $
                map (.label) (nameWaypoint one 1 "overnight") @?= [Just "OVERNIGH"]
            , testCase "left blank, the waypoint stays unnamed" $
                map (.label) (nameWaypoint one 1 "  ") @?= [Nothing]
            ]
        , testCase "a new waypoint is a plain waypoint; retyping changes only the one numbered" $ do
            let two = addWaypoint (addWaypoint [] here) here
            map (.pointType) two @?= [PlainWaypoint, PlainWaypoint]
            let typed = retypeWaypoint two 2 Start
            map (.pointType) typed @?= [PlainWaypoint, Start]
            [(typeText t, typeCode t) | t <- [minBound .. maxBound]]
                @?= [ ("WAYPOINT", "WP")
                    , ("PARKING", "PK")
                    , ("START", "ST")
                    , ("BREAK", "BR")
                    , ("NIGHT STOP", "NS")
                    , ("END", "EN")
                    ]
        , testProperty "the next index is the lowest that no waypoint holds" $
            \(indexes :: [Positive Int]) ->
                let taken = map getPositive indexes
                    next = nextIndex (map numbered taken)
                in notElem next taken .&&. filter (`notElem` taken) [1 .. next - 1] === []
        ]
  where
    one = [numbered 1]
