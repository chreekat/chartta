module Chartta.Map.FitTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Map.Fit
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (Gen, choose, forAllShrink, listOf, shrinkList, testProperty)

closeTo :: Double -> Double -> Double -> Bool
closeTo expected tolerance actual = abs (actual - expected) <= tolerance

-- | Where a place lands in a window showing a fit, in logical pixels from its top left.
inWindow
    :: Place
    -> Fit
    -> Double
    -- ^ The window's width.
    -> Double
    -- ^ The window's height.
    -> (Double, Double)
inWindow place fit width height =
    (x place - x fit.center + width / 2, y place - y fit.center + height / 2)
  where
    world = 512 * 2 ** fit.zoom
    x p = (p.lon + 180) / 360 * world
    y p =
        let phi = p.lat * pi / 180
         in (1 - log (tan phi + 1 / cos phi) / pi) / 2 * world

mark
    :: Place
    -> Double
    -- ^ The reach to the right.
    -> Mark
mark at right = Mark{at, left = 5, right, up = 9, down = 9}

-- | A mark somewhere in Finland, reaching up to a label's length each way.
genMark :: Gen Mark
genMark = do
    lat <- choose (60, 70)
    lon <- choose (20, 31)
    left <- choose (0, 60)
    right <- choose (0, 60)
    up <- choose (0, 60)
    down <- choose (0, 60)
    pure Mark{at = Place{lat, lon}, left, right, up, down}

-- | A mark reaching nowhere, at the same place.
shrinkMark :: Mark -> [Mark]
shrinkMark m = [bare | let bare = Mark{at = m.at, left = 0, right = 0, up = 0, down = 0}, bare /= m]

genMarks :: Gen (NonEmpty Mark)
genMarks = (:|) <$> genMark <*> listOf genMark

shrinkMarks :: NonEmpty Mark -> [NonEmpty Mark]
shrinkMarks (first :| rest) =
    [m :| ms | m : ms <- shrinkList shrinkMark (first : rest)]

tests :: TestTree
tests =
    testGroup
        "Map.Fit"
        [ testCase "the marks fill the window as far as they fit, their reach whole inside it, centered" $ do
            let west = Place{lat = 68, lon = 24}
                east = Place{lat = 68.02, lon = 24.1}
                marks = mark west 0 :| [mark east 60]
                width = 400
                height = 300
                fit = fitMarks marks width height 16
                (wx, wy) = inWindow west fit width height
                (ex, ey) = inWindow east fit width height
            -- Wider than tall, so the width binds: the west mark's left edge and the east label's right end at
            -- the window's sides.
            assertBool "west edge" (closeTo 0 0.01 (wx - 5))
            assertBool "east edge" (closeTo width 0.01 (ex + 60))
            assertBool "top" (ey - 9 >= 0)
            assertBool "bottom" (wy + 9 <= height)
            assertBool "centered" (closeTo (height / 2) 0.01 ((ey - 9 + wy + 9) / 2))
        , testCase "a lone mark or close ones stop at the most zoom" $ do
            let here = Place{lat = 68, lon = 24}
                fit = fitMarks (NonEmpty.singleton (mark here 0)) 400 300 16
            fit.zoom @?= 16
            assertBool "center" (closeTo here.lat 1e-6 fit.center.lat)
        , testProperty "every mark's reach is inside the window" $
            forAllShrink genMarks shrinkMarks $ \marks ->
                let width = 400
                    height = 300
                    fit = fitMarks marks width height 16
                    inside m =
                        let (x, y) = inWindow m.at fit width height
                         in x - m.left >= -0.01
                                && x + m.right <= width + 0.01
                                && y - m.up >= -0.01
                                && y + m.down <= height + 0.01
                 in all inside marks
        ]
