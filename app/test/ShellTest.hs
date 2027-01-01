module ShellTest (tests, middleOf, shownIn) where

import Data.Foldable (for_)
import Data.List (find)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (Positive (..), conjoin, counterexample, testProperty, (===))

import Chartta.Camera (Place (..), Point (..), Size (..))
import Chartta.Closing (Ahead (..))
import Chartta.Credits
import Chartta.Drawing
import Chartta.Mode
import Chartta.PointMenu (listing)
import Chartta.PointPage (Asking (..), Format (..), PointPage (..), promptOf)
import Chartta.Points (PointType (NightStop), Points, Waypoint (..))
import Chartta.RouteMenu (Picking (..))
import Chartta.RouteMenu qualified as RouteMenu
import Chartta.RoutePage (RouteAction (..), RoutePage (RoutePage, picked), prompted, window)
import Chartta.RoutePage qualified as RoutePage
import Chartta.Routes (Plan (..), Routes (..), noRoutes, setOut)
import Chartta.Shell
import Chartta.Tracking (Freshness (..))
import PointPageTest (formats)

shown :: Mode -> Screen
shown = shownWith []

-- | With these lines in the position's window, if any.
shownWith :: [Text] -> Mode -> Screen
shownWith lines' mode =
    Screen
        { size = Size{width = 411.4, height = 866.3}
        , mode
        , offLimits = Set.empty
        , hue = 120
        , brightness = 0.7
        , gridStatus = "3.7KM"
        , mapPercent = Just 7
        , credits = []
        , advisories = []
        , listing = case mode of
            PointMenuMode _ open -> Just (listing (\_ _ -> ["A", "B", "C"]) open 0 reviewable)
            _ -> Nothing
        , band = case mode of
            RouteMenuMode _ picking -> Just (RouteMenu.band 0 picking planned)
            _ -> Nothing
        , route = window 0 planned <$> routePageIn mode
        , scrolled = 0
        , position = if null lines' then Nothing else Just lines'
        , positionFreshness = Live
        , heading = case mode of MapMode _ -> Just "167"; _ -> Nothing
        , ahead =
            if showsAhead mode
                then Just Ahead{name = "W12", distance = Just 12.34, speed = Just 3.6, time = Just 4000}
                else Nothing
        , points = reviewable
        , review = Nothing
        , prompt = maybe (prompted =<< routePageIn mode) (promptOf Nothing reviewable) (pointPageIn mode)
        , covered = 0
        , box = Nothing
        }

-- | The one that the POINT sub-page reviews here.
reviewable :: Points
reviewable = Map.singleton 3 Waypoint{place = Place{lat = 68, lon = 24}, label = Just "LUNCH", kind = NightStop}

-- | Along a route that has more than its window shows.
planned :: Plan
planned =
    Plan{points = reviewable, routes = noRoutes{sequences = Map.singleton "A" (replicate 6 3)}, navigation = setOut}

-- | Every page and sub-page, with each menu that can be open there.
modes :: [Mode]
modes =
    [MapMode mapPage{subPage, menu, ahead = Shown} | subPage <- subPages, menu <- Nothing : (Just <$> [minBound ..])]
        <> [LicenseMode mapPage{subPage = UtilSubPage}]
        <> [ PointMenuMode mapPage{subPage = PointSubPage PointPage{reviewing = Just 3, format = Reviewing Quiet}} open
           | open <- [Nothing, Just 3]
           ]
        <> [RouteMenuMode mapPage picking | picking <- [Following, Emptying Nothing, Emptying (Just "B")]]

-- | Every one.
subPages :: [SubPage]
subPages =
    [NoSubPage, ShowSubPage, UtilSubPage, DeletingMaps]
        <> [PointSubPage PointPage{reviewing = Just 3, format} | format <- formats]
        <> [ RouteSubPage RoutePage{picked = Just 3, format}
           | format <-
                [ RoutePage.Reviewing
                , RoutePage.Adding Quiet
                , RoutePage.Adding AskingPoint
                , RoutePage.Drawing
                , RoutePage.Removing
                , RoutePage.Directing
                ]
           ]

-- | Each line of text and where it is.
written :: [Shape] -> [(Text, Rect)]
written = concatMap $ \case
    Words at size _ _ text ->
        [ ( text
          , Rect
                { left = at.x
                , top = at.y
                , right = at.x + letterWidth size * fromIntegral (Text.length text)
                , bottom = at.y + lineHeight size
                }
          )
        ]
    Inside _ inside -> written inside
    _ -> []

-- | Where a text is shown, or its first line.
shownIn :: Screen -> Text -> Maybe Rect
shownIn screen text = snd <$> find ((`elem` take 1 (Text.lines text)) . fst) (written (drawing screen))

middleOf :: Rect -> Point
middleOf rect = Point{x = (rect.left + rect.right) / 2, y = (rect.top + rect.bottom) / 2}

place :: Screen -> Text -> IO Rect
place screen text = maybe (fail (show text <> " is not shown")) pure (shownIn screen text)

overlap :: Rect -> Rect -> Bool
overlap a b = a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom

tests :: TestTree
tests =
    testGroup
        "Shell"
        [ testCase "each of a mode's keys is shown, and a touch in the middle of its label presses it" $
            for_ modes $ \mode -> do
                let keys = softKeys Set.empty reviewable mode
                for_ [key | Just key <- keys.left <> keys.right <> keys.bottom, key.label `notElem` [centerMark, backMark, onMark, upMark, downMark]] $ \key -> do
                    -- REVERSE ROUTE has the word ROUTE too.
                    let line = take 1 (Text.lines key.label)
                        found = [targetAt (shown mode) (middleOf rect) | (text, rect) <- written (drawing (shown mode)), text `elem` line]
                    assertBool (show (mode, key.label, found)) (Just (if key.display == Disabled then Dead else Press key.action) `elem` found)
        , testCase "the crosshairs are a key without a word, below N-UP" $ do
            let screen = shown (MapMode mapPage)
            nUp <- middleOf <$> place screen "N-UP"
            targetAt screen nUp{y = nUp.y + keyHeight} @?= Just (Press ToggleCenter)
            shownIn screen centerMark @?= Nothing
        , testCase "the position's window lies clear of the keys, and the map isn't touched through it" $ do
            let screen = shownWith ["                           ±12M", "N68 10.39 E024 5.53            "] (MapMode mapPage)
            place' <- place screen "N68 10.39 E024 5.53            "
            targetAt screen (middleOf place') @?= Just Dead
            for_ ["SHOW", "POSITION", "N-UP", "ZOOM", "UTIL"] $ \label -> do
                key <- place screen label
                assertBool (show label) (not (overlap key place'))
        , testCase "no label lies over another or past the display's edge" $
            for_ modes $ \mode -> do
                let labels = [found | found@(text, _) <- written (drawing (shown mode){advisories = ["MAP © MAANMITTAUSLAITOS"]}), Text.length text > 1]
                for_ (zip [0 :: Int ..] labels) $ \(n, (text, rect)) -> do
                    assertBool (show (text, rect)) (rect.left >= 0 && rect.right <= 411.4)
                    for_ (drop (n + 1) labels) $ \(other, rect') ->
                        assertBool (show (mode, text, other)) (not (overlap rect rect') || mode == LicenseMode mapPage{subPage = UtilSubPage})
        , testCase "a key off limits can't be pressed, nor the map through it" $ do
            let screen = (shown (MapMode mapPage)){offLimits = Set.singleton ToggleNorthUp}
            label <- place screen "N-UP"
            targetAt screen (middleOf label) @?= Just Dead
        , testCase "a side key takes touches a margin past its label and its full height, and leaves the map beside it" $ do
            let screen = shown (MapMode mapPage)
            label <- place screen "SHOW"
            let middle = middleOf label
            targetAt screen middle{x = label.right + 8} @?= Just (Press ToggleShow)
            targetAt screen middle{y = middle.y - keyHeight / 2 + 2} @?= Just (Press ToggleShow)
            targetAt screen middle{x = label.right + 20} @?= Nothing
        , testCase "the route runs up its window, and END at its top does nothing but for ADD" $ do
            let page = RoutePage{picked = Just 4, format = RoutePage.Adding Quiet}
                with page' = (shown (MapMode mapPage{subPage = RouteSubPage page'})){route = Just (window 0 planned{routes = noRoutes{sequences = Map.singleton "A" [3, 12]}} page')}
            first <- place (with page) "W03"
            second <- place (with page) "W12"
            end <- place (with page) "END"
            (first.top - second.top, second.top - end.top) @?= (keyHeight, keyHeight)
            targetAt (with page) (middleOf second) @?= Just (InRows (Just (OnRoute (PressRow 1))))
            targetAt (with page) (middleOf end) @?= Just (InRows (Just (OnRoute (PressRow 2))))
            targetAt (with page{picked = Nothing}) (middleOf end) @?= Just (InRows Nothing)
        , testCase "how far the destination is shows in fixed columns: whole meters when near, blank when unknown" $ do
            let shows' it = filter (not . Text.null . Text.strip . fst) (written (drawing (shown (MapMode mapPage{grid = Hidden})){advisories = [], ahead = Just it, heading = Nothing}))
                texts it = [Text.strip text | (text, rect) <- shows' it, rect.top > 700, rect.bottom < 780]
                far = Ahead{name = "W02", distance = Just 1.25, speed = Just 3.6, time = Just 1200}
                start text it = maybe (-1) (.right) (lookup text (shows' it))
            texts far @?= ["W02", "1.2", "KM", "4", "00:20"]
            texts far{distance = Just 0.123, speed = Nothing, time = Just 100} @?= ["W02", "123", "M", "0", "1:40"]
            texts Ahead{name = "", distance = Nothing, speed = Nothing, time = Nothing} @?= ["0"]
            assertBool "one under the other" (abs (start "1.2" far - start "00:20" far) < 1e-9)
        , testCase "a menu shows its value, and takes touches in place of the column" $ do
            for_ [(BrightnessMenu, "70%"), (HueMenu, "120°"), (ZoomMenu, "OUT")] $ \(menu, text) -> do
                let screen = shown (MapMode mapPage{subPage = ShowSubPage, menu = Just menu})
                label <- place screen text
                targetAt screen (middleOf label) @?= Just (InMenu menu)
        , testCase "advisories show in a strip across the top, with CLR to clear them" $ do
            let screen = (shown (MapMode mapPage)){advisories = ["LOCATION OFF", "NO GPS FIX"]}
            off <- place screen "LOCATION OFF"
            fix <- place screen "NO GPS FIX"
            assertBool "in order at the top" (off.top < fix.top && fix.bottom < keyHeight)
            clear <- place screen "CLR"
            targetAt screen (middleOf clear) @?= Just ClearAdvisories
            targetAt screen (middleOf off) @?= Just Dead
        , testCase "the LICENSE page can be scrolled to the last credit, clear of the keys" $ do
            let credits = creditsFor [("MAP", [])]
                page = (shown (LicenseMode mapPage)){credits}
                end = page{scrolled = scrollEnd page.size credits}
                lines' credit = concatMap (wrapped 46) [credit.use, credit.owner, credit.license, credit.url]
            key <- place page "UTIL"
            assertBool "there is more than fits" (scrollEnd page.size credits > 0)
            for_ (lines' (last credits)) $ \line -> do
                rect <- place end line
                assertBool (show line) (rect.bottom < key.top - 8)
            targetAt page Point{x = 200, y = 500} @?= Just Scroll
            targetAt page Point{x = 200, y = 100} @?= Just Dead
        , testProperty "a wrapped text has the same words in lines that fit" $ \(Positive most) parts ->
            let text = Text.unwords (Text.pack . map (const 'x') . (() :) <$> (parts :: [[()]]))
                lines' = wrapped most text
             in counterexample (show lines') $
                    conjoin [Text.concat (Text.words text) === Text.concat (concatMap Text.words lines'), all ((<= most) . Text.length) lines' === True]
        ]
