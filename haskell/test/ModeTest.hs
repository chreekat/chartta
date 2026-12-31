module ModeTest (tests) where

import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes)
import Data.Set qualified as Set
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertBool, testCase, (@?=))

import Chartta.Camera (Place (..), Size (..))
import Chartta.Look
import Chartta.Mode hiding (press)
import Chartta.Mode qualified as Mode
import Chartta.PointPage (Adding (..), Asking (..), Draft (..), Format (..), PointPage (..), Question (..), pointPage)
import Chartta.Points (PointType (NightStop, Start), Waypoint (..))
import Chartta.RouteMenu (RoutesAction (..))
import Chartta.RoutePage (RouteAction (..), RoutePage (..), routePage)
import Chartta.Routes (unplanned)

keysOf :: Mode -> SoftKeys
keysOf = softKeys Set.empty Map.empty

labels :: [Maybe SoftKey] -> [Maybe Text]
labels = map (fmap (.label))

-- | With no points on the map.
press :: Action -> Mode -> Mode
press action mode = snd (Mode.press action (unplanned, mode))

pressed :: MapPage -> [Action] -> Mode
pressed page = foldl (flip press) (MapMode page)

near :: Double -> Double -> Assertion
near a b = assertBool (show a <> " is not " <> show b) (abs (a - b) < 1e-9)

tests :: TestTree
tests =
    testGroup
        "Mode"
        [ testCase "a key whose action is off limits shows disabled, the rest as they were" $ do
            let page = MapMode mapPage{subPage = ShowSubPage}
                keys = softKeys (Set.singleton (Open HueMenu)) Map.empty page
            [(key.label, key.action) | key <- catMaybes keys.left, key.display == Disabled] @?= [("HUE", Open HueMenu)]
            keys.right @?= (keysOf page).right
            keys.bottom @?= (keysOf page).bottom
        , testCase "N-UP is boxed while north is up and plain while free" $ do
            let nUp orientation = take 1 (keysOf (MapMode mapPage{orientation})).right
            nUp NorthUp @?= [Just (SoftKey "N-UP" Nowhere Boxed ToggleNorthUp)]
            nUp Free @?= [Just (SoftKey "N-UP" Nowhere Plain ToggleNorthUp)]
        , testCase "N-UP frees the orientation and turns north up" $ do
            pressed mapPage [ToggleNorthUp] @?= MapMode mapPage{orientation = Free}
            pressed mapPage [ToggleNorthUp, ToggleNorthUp] @?= MapMode mapPage
        , testCase "ZOOM opens in place of the right column, and a tap closes it" $ do
            let open = pressed mapPage [Open ZoomMenu]
            labels (keysOf (MapMode mapPage)).right @?= [Just "N-UP", Just centerMark, Just "ZOOM"]
            (keysOf open).right @?= []
            (keysOf open).left @?= (keysOf (MapMode mapPage)).left
            press CloseMenu open @?= MapMode mapPage
        , testCase "SHOW has BRIGHT, GRID, WAYPOINT DATA and HUE, each menu in place of the left column" $ do
            let page = mapPage{subPage = ShowSubPage}
            labels (keysOf (MapMode page)).left @?= [Just "SHOW", Just "BRIGHT", Just "GRID", Just "WAYPOINT DATA", Just "HUE"]
            for2 [BrightnessMenu, HueMenu] $ \menu -> do
                let open = pressed page [Open menu]
                (keysOf open).left @?= []
                (keysOf open).right @?= (keysOf (MapMode page)).right
                press CloseMenu open @?= MapMode page
        , testCase "GRID and FRAME are boxed while on" $ do
            let display page action = [key.display | key <- catMaybes (let keys = keysOf (MapMode page) in keys.left <> keys.right), key.action == action]
                show' = mapPage{subPage = ShowSubPage}
                util = mapPage{subPage = UtilSubPage}
            display show' ToggleGrid @?= [Boxed]
            display show'{grid = Hidden} ToggleGrid @?= [Plain]
            display util ToggleFrame @?= [Boxed]
            display util{frame = Hidden} ToggleFrame @?= [Plain]
            pressed show' [ToggleGrid] @?= MapMode show'{grid = Hidden}
        , testCase "POSITION is at L2 of the main page alone, and boxed while on" $ do
            let left page = [(key.label, key.display) | Just key <- drop 1 (keysOf page).left]
            left (MapMode mapPage) @?= [("POSITION", Plain)]
            left (pressed mapPage [TogglePosition]) @?= [("POSITION", Boxed)]
            pressed mapPage [TogglePosition, TogglePosition] @?= MapMode mapPage
        , testCase "the crosshairs are boxed while the map keeps to the position, and leave N-UP as it was" $ do
            let page = pressed mapPage{orientation = Free} [ToggleCenter]
            page @?= MapMode mapPage{orientation = Free, centering = OnPosition}
            [key.display | Just key <- (keysOf page).right, key.action == ToggleCenter] @?= [Boxed]
            pressed (mapOf page) [ToggleCenter] @?= MapMode mapPage{orientation = Free}
        , testCase "UTIL has LICENSE at B2 and FRAME at R6" $ do
            let keys = keysOf (pressed mapPage [ToggleUtil])
            labels keys.bottom @?= [Nothing, Just "LICENSE", Nothing, Just "UTIL"]
            labels keys.right @?= [Just "N-UP", Just centerMark, Just "ZOOM", Nothing, Nothing, Just "FRAME"]
            labels keys.left @?= [Nothing, Nothing, Nothing, Just "DELETE\nMAPS"]
        , testCase "DELETE MAPS at L4 gives way to its YES and NO, and comes back once either is pressed" $ do
            let util = mapPage{subPage = UtilSubPage}
                asking = pressed util [AskToDeleteMaps]
            labels (keysOf asking).left @?= [Nothing, Nothing, Just "YES", Just "NO"]
            (keysOf asking).bottom @?= (keysOf (MapMode util)).bottom
            for2 [DeleteMaps, KeepMaps] $ \answer -> press answer asking @?= MapMode util
            press ToggleUtil asking @?= MapMode mapPage
        , testCase "POINT is at B2, boxed while its sub-page is open, but for UTIL; it opens the sub-page and closes it" $ do
            let bottom mode = [(key.label, key.display) | Just key <- take 2 (keysOf mode).bottom]
                page = pressed mapPage [TogglePoint]
            bottom (MapMode mapPage) @?= [("POINT", Plain)]
            page @?= MapMode mapPage{subPage = PointSubPage pointPage}
            bottom page @?= [("POINT", Boxed)]
            (keysOf page).right @?= (keysOf (MapMode mapPage)).right
            press TogglePoint page @?= MapMode mapPage
            press TogglePoint (MapMode mapPage{subPage = ShowSubPage}) @?= page
        , testCase "each of POINT's formats has its keys at the left" $ do
            let points = Map.singleton 3 Waypoint{place = Place{lat = 68, lon = 24}, label = Nothing, kind = NightStop}
                left format =
                    [ (slot, key.label, key.display)
                    | (slot, Just key) <-
                        zip [1 :: Int ..] (softKeys Set.empty points (MapMode mapPage{subPage = PointSubPage PointPage{reviewing = Just 3, format}})).left
                    ]
                draft = Draft{at = Nothing, kind = Start, label = Nothing}
            left (Reviewing Quiet) @?= [(1, "POINT>\nW03", Plain), (2, "ADD", Plain), (3, "EDIT", Plain), (4, "DEL", Plain)]
            take 1 (left (Reviewing AskingPoint)) @?= [(1, "POINT>\nW03", Entering)]
            left (Adding Placing) @?= [(1, "TYPE>", Plain), (2, "ADD", Boxed)]
            left (Adding (Describing draft AskType)) @?= [(1, "TYPE>\nSTART", Entering), (2, "ADD", Boxed)]
            left (Adding (Describing draft{at = Just Place{lat = 68, lon = 24}} AskType)) @?= [(2, "ADD", Boxed)]
            left (Editing Nothing) @?= [(1, "TYPE>\nNIGHT STOP", Plain), (3, "EDIT", Boxed)]
            left (Deleting Quiet) @?= [(1, "POINT>\nW03", Plain), (3, "YES", Plain), (4, "NO", Plain), (5, "MULTIPLE", Plain)]
            left (Deleting AskingPoint)
                @?= [(1, "POINT>\nW03", Entering), (3, "YES", Disabled), (4, "NO", Plain), (5, "MULTIPLE", Plain)]
            left (DeletingMany Set.empty) @?= [(3, "YES", Plain), (4, "NO", Plain), (5, "MULTIPLE", Boxed)]
        , testCase "ROUTE at B3 opens its sub-page, with its keys at the left and its window's arrows at the right" $ do
            let page = pressed mapPage [Open ZoomMenu, ToggleRoute]
                known = [(slot, key.label, key.display) | (slot, Just key) <- zip [1 :: Int ..] (keysOf page).left]
            page @?= MapMode mapPage{subPage = RouteSubPage routePage}
            labels (keysOf page).bottom @?= [Nothing, Just "POINT", Just "ROUTE", Just "RT MENU"]
            known @?= [(1, "SHOW", Plain), (2, "ADD", Plain), (3, "DRAW", Plain), (4, "DEL", Plain), (5, "DIR", Plain)]
            [(slot, key.action) | (slot, Just key) <- zip [1 :: Int ..] (keysOf page).right] @?= [(1, NextPage), (6, PageBefore)]
            for2 [(ToggleAdding, "ADD"), (ToggleDrawing, "DRAW"), (ToggleRemoving, "DEL"), (ToggleDirecting, "DIR")]
                $ \(action, label) -> do
                    let on = press (OnRoute action) page
                    [key.label | key <- catMaybes (keysOf on).left, key.display == Boxed] @?= [label]
                    press (OnRoute action) on @?= page
            let naming = onRoutePage (\it -> it{picked = Just 7}) (press (OnRoute ToggleNaming) (press (OnRoute ToggleAdding) page))
            take 1 (keysOf naming).left @?= [Just (SoftKey "POINT>\nW07" Nowhere Entering (OnRoute ToggleNaming))]
            press ToggleRoute page @?= MapMode mapPage
        , testCase "RT MENU has a page of its own: its arrows at B1 and B2, NEW and DELETE at L4 and L5, REVERSE ROUTE at R5" $ do
            let route = MapMode mapPage{orientation = Free, subPage = RouteSubPage routePage}
                listed = press ToggleRouteMenu route
                known = map (fmap (\key -> (key.label, key.display)))
                left mode = known (drop 3 (keysOf mode).left)
            known (keysOf listed).bottom @?= [Just (backMark, Plain), Just (onMark, Plain), Just ("ROUTE", Partial), Just ("RT MENU", Boxed)]
            known (keysOf listed).right @?= [Nothing, Nothing, Nothing, Nothing, Just ("REVERSE\nROUTE", Plain)]
            left listed @?= [Just ("NEW", Boxed), Just ("DELETE", Plain)]
            left (press (OnRoutes PickToEmpty) listed) @?= [Just ("NEW", Plain), Just ("DELETE", Boxed)]
            left (press (OnRoutes (PressColumn "B")) (press (OnRoutes PickToEmpty) listed)) @?= [Just ("YES", Plain), Just ("NO", Plain)]
            press ToggleRouteMenu listed @?= route
            press ToggleRoute listed @?= MapMode mapPage{orientation = Free}
        , testCase "PT MENU, in place of UTIL on the POINT sub-page, opens a page of its own with two arrows" $ do
            let point = MapMode mapPage{orientation = Free, subPage = PointSubPage pointPage}
                listed = press TogglePointMenu point
                keys = keysOf listed
                known = map (fmap (\key -> (key.label, key.display, key.action)))
            drop 3 (known (keysOf point).bottom) @?= [Just ("PT MENU", Plain, TogglePointMenu)]
            known keys.top @?= [Just (backMark, Plain, PageBefore), Just (onMark, Plain, NextPage)]
            known keys.bottom
                @?= [Nothing, Just ("POINT", Partial, TogglePoint), Nothing, Just ("PT MENU", Boxed, TogglePointMenu)]
            (keys.left, keys.right) @?= ([], [])
            press TogglePointMenu listed @?= point
            press TogglePoint listed @?= MapMode mapPage{orientation = Free}
        , testCase "a row of PT MENU expands alone, and gives its point to review, the map its own again" $ do
            let page = mapPage{centering = OnPosition, subPage = PointSubPage pointPage}
                listed = PointMenuMode page Nothing
            press (Expand 7) listed @?= PointMenuMode page (Just 7)
            press (Expand 8) (press (Expand 7) listed) @?= PointMenuMode page (Just 8)
            press (Expand 7) (press (Expand 7) listed) @?= listed
            press (Acquire 7) listed
                @?= MapMode page{centering = Loose, subPage = PointSubPage PointPage{reviewing = Just 7, format = Reviewing Quiet}}
        , testCase "LICENSE opens a page of its own; LICENSE returns to UTIL, and UTIL to the main page" $ do
            let util = mapPage{subPage = UtilSubPage}
                page = pressed util [ToggleLicense]
                keys = keysOf page
            [(key.label, key.display) | key <- catMaybes (keys.left <> keys.right <> keys.bottom)]
                @?= [("LICENSE", Boxed), ("UTIL", Partial)]
            press ToggleLicense page @?= MapMode util
            press ToggleUtil page @?= MapMode mapPage
        , testCase "changing sub-page or page closes an open menu" $
            for2 [ToggleShow, ToggleUtil, TogglePoint, ToggleLicense] $ \action ->
                (mapOf (pressed mapPage [Open ZoomMenu, action])).menu @?= Nothing
        , testCase "a change of hue is a fraction of the whole wheel, wrapping around" $ do
            near (adjustHue 0.25 120) 210
            near (adjustHue 0.1 350) 26
            near (adjustHue (-0.1) 10) 334
        , testCase "the ink starts MPD green and keeps its saturation at every hue" $ do
            chromeInk initialHue @?= Color 0xff33ff33
            chromeInk 0 @?= Color 0xffff3333
            chromeInk 240 @?= Color 0xff3333ff
            chromeInk 60 @?= Color 0xffffff33
            chromeInk 30 @?= Color 0xffff9933
        , testCase "a change of brightness is a fraction of its range, and stays within it" $ do
            near (adjustBrightness 0.25 0.6) (0.6 + (1 - minBrightness) / 4)
            adjustBrightness 0.1 0.95 @?= 1
            adjustBrightness (-0.1) (minBrightness + 0.05) @?= minBrightness
        , testCase "three grid squares span the display's narrow side" $ do
            gridSquare Size{width = 390, height = 800} @?= 130
            gridSquare Size{width = 800, height = 390} @?= 130
        , testCase "the grid status is the square's side in kilometers, or meters under one" $
            map gridStatus [12.4, 3.74, 1, 0.853, 0.04, 0.0037, 0.00012] @?= ["12KM", "3.7KM", "1.0KM", "850M", "40M", "3.7M", "0.1M"]
        ]
    where
        for2 = flip mapM_
