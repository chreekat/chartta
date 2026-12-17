module Chartta.Modes.ModeTest (tests) where

import Chartta.Geo (Place (..), distanceKm)
import Chartta.Modes.Mode
import Chartta.Points.Review (reviewLines, routeReviewLines)
import Chartta.Points.Waypoint (PointType (..), Waypoint (..), indexLimit, indexText, labelLimit, mapText)
import Chartta.Routes.Navigation (Navigation (..), initialNavigation)
import Chartta.Routes.Route (Routes (..), currentRoute, initialRoutes, withRoute, withSequence)
import Chartta.Tracking (Freshness (..))
import Control.Monad (join)
import Data.Foldable (for_)
import Data.List ((!?))
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (NominalDiffTime, UTCTime (..), addUTCTime, fromGregorian, utc)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (chooseInt, forAllShrink, listOf, shrink, testProperty, (.&&.), (===))

-- | The map page with a sub-page open, all else as at first.
on :: SubPage -> Mode
on subPage = MapMode initialMapPage{subPage}

-- | The main page.
mainPage :: Mode
mainPage = MapMode initialMapPage

-- | The POINT sub-page as it opens with no waypoint to review.
pointPage :: SubPage
pointPage = PointSubPage Nothing NoPointPrompt

-- | A mode's soft keys with no waypoints and nothing off limits.
keys :: Mode -> SoftKeyLayout
keys mode = softKeys mode [] Set.empty

-- | The mode after an action, and its effect, with an empty route and no waypoints.
press :: Mode -> Action -> (Mode, Maybe Effect)
press mode action = step mode action [] Nothing 0

-- | The key in a slot of a row or column, if the slot is there and holds one.
slot :: [Maybe a] -> Int -> Maybe a
slot row i = join (row !? i)

spec :: Text -> Opens -> KeyDisplay -> Action -> SoftKeySpec
spec label opens display action = SoftKeySpec{label, opens, display, action}

-- | A plain, unnamed waypoint.
plain :: Int -> Place -> Waypoint
plain index position = Waypoint{index, position, label = Nothing, pointType = PlainWaypoint}

-- | A plain waypoint with a label.
named :: Int -> Place -> Text -> Waypoint
named index position label = Waypoint{index, position, label = Just label, pointType = PlainWaypoint}

date :: UTCTime
date = UTCTime (fromGregorian 2026 1 1) 0

-- | The status window with no position known, on no route.
statusOf :: Mode -> [Waypoint] -> Maybe Status
statusOf mode waypoints = status utc mode waypoints Nothing date [] initialNavigation

-- | A waypoint's full review, as the status window shows it.
fullReview :: Waypoint -> Maybe Place -> Status
fullReview waypoint here = PointReview (Text.intercalate "\n" (reviewLines utc waypoint here date))

-- | The route menu as it opens over a map page.
routeMenuOver :: MapPage -> Mode
routeMenuOver page = RouteMenuMode RouteMenu{map = page, select = NewRoute, scroll = 0, deleting = Nothing}

typeChoices :: [Text]
typeChoices = ["WAYPOINT", "PARKING", "START", "BREAK", "NIGHT STOP", "END"]

tests :: TestTree
tests =
    testGroup
        "Modes.Mode"
        [ presentPositionTests
        , waypointStatusTests
        , showTests
        , multipleDeleteTests
        , mapKeyTests
        , northUpTests
        , crosshairsTests
        , pointTests
        , addTests
        , testCase
            ( "a tap on the map drops a waypoint in ADD format, reviews one on the POINT sub-page, and does nothing "
                <> "without a sub-page"
            )
            $ do
                mapTap (on (PointAdd Nothing TypeField)) @?= Just DropWaypoint
                mapTap (on pointPage) @?= Just ReviewWaypoint
                mapTap mainPage @?= Nothing
        , deleteTests
        , reviewTests
        , editTests
        , dropTests
        , zoomMenuTests
        , brightnessMenuTests
        ]

mapKeyTests :: TestTree
mapKeyTests =
    testGroup
        "MAP mode soft keys"
        [ testCase "a key whose action is off limits shows disabled, the rest as they were" $ do
            let showPage = on ShowSubPage
                limited = softKeys showPage [] (Set.singleton OpenHueMenu)
                hue = [k | Just k <- limited.left, k.label == "HUE"]
            map (.display) hue @?= [Disabled]
            map (.action) hue @?= [OpenHueMenu]
            limited.right @?= (keys showPage).right
            limited.bottom @?= (keys showPage).bottom
        , testCase "N-UP is boxed while north is up and plain while free" $ do
            let up = (keys (MapMode initialMapPage{orientation = NorthUp})).right
                free = (keys (MapMode initialMapPage{orientation = FreeOrientation})).right
            slot up 0 @?= Just (spec "N-UP" OpensNothing Boxed ToggleNorthUp)
            slot free 0 @?= Just (spec "N-UP" OpensNothing Plain ToggleNorthUp)
        , testCase "the crosshairs sit below N-UP, boxed while the map follows the position" $ do
            slot (keys mainPage).right 1 @?= Just (spec centerMark OpensNothing Plain ToggleCenter)
            let following = (keys (MapMode initialMapPage{centering = Following})).right
            (.display) <$> slot following 1 @?= Just Boxed
        ]

northUpTests :: TestTree
northUpTests =
    testGroup
        "pressing N-UP"
        [ testCase "while free turns north up and faces the map north" $
            press (MapMode initialMapPage{orientation = FreeOrientation}) ToggleNorthUp
                @?= (MapMode initialMapPage{orientation = NorthUp}, Just FaceNorth)
        , testCase "while north is up frees the orientation and leaves the map" $
            press (MapMode initialMapPage{orientation = NorthUp}) ToggleNorthUp
                @?= (MapMode initialMapPage{orientation = FreeOrientation}, Nothing)
        , testCase "leaves the map following the position" $ do
            let (mode, _) = press (MapMode initialMapPage{centering = Following}) ToggleNorthUp
            (mapOf mode).centering @?= Following
        ]

crosshairsTests :: TestTree
crosshairsTests =
    testGroup
        "the crosshairs"
        [ testCase "starts the map following the position, centered on it now" $
            press (MapMode initialMapPage{orientation = FreeOrientation}) ToggleCenter
                @?= ( MapMode initialMapPage{orientation = FreeOrientation, centering = Following}
                    , Just CenterOnPosition
                    )
        , testCase "again stops it following" $
            press (MapMode initialMapPage{centering = Following}) ToggleCenter @?= (mainPage, Nothing)
        ]

zoomMenuTests :: TestTree
zoomMenuTests =
    testGroup
        "the zoom menu"
        [ testCase "ZOOM sits below the crosshairs" $
            slot (keys mainPage).right 2 @?= Just (spec "ZOOM" OpensNothing Plain OpenZoomMenu)
        , testCase "pressing ZOOM opens it in place of the right column" $ do
            let (opened, _) = press mainPage OpenZoomMenu
            opened @?= MapMode initialMapPage{menu = ZoomMenu}
            (keys opened).right @?= []
        , testCase "a tap in it closes it" $
            press (MapMode initialMapPage{menu = ZoomMenu}) CloseMenu @?= (mainPage, Nothing)
        ]

brightnessMenuTests :: TestTree
brightnessMenuTests =
    testGroup
        "the brightness menu"
        [ testCase "BRIGHT sits at L2 on the SHOW sub-page, and nowhere else" $ do
            slot (keys (on ShowSubPage)).left 1 @?= Just (spec "BRIGHT" OpensNothing Plain OpenBrightnessMenu)
            let sideLabels subPage = [k.label | Just k <- (keys (on subPage)).left <> (keys (on subPage)).right]
            map (elem "BRIGHT" . sideLabels) [NoSubPage, pointPage] @?= [False, False]
        , testCase "pressing BRIGHT opens it in place of the left column, and a tap in it closes it" $ do
            let showPage = on ShowSubPage
                (opened, _) = press showPage OpenBrightnessMenu
            opened @?= MapMode initialMapPage{subPage = ShowSubPage, menu = BrightnessMenu}
            (keys opened).left @?= []
            (keys opened).right @?= (keys showPage).right
            press opened CloseMenu @?= (showPage, Nothing)
        ]

presentPositionTests :: TestTree
presentPositionTests =
    testGroup
        "POSITION"
        [ testCase "POSITION sits at L2 on the main page, boxed while on, and toggles it" $ do
            slot (keys mainPage).left 1 @?= Just (spec "POSITION" OpensNothing Plain TogglePresentPosition)
            (.display) <$> slot (keys shown).left 1 @?= Just Boxed
            press mainPage TogglePresentPosition @?= (shown, Nothing)
            press shown TogglePresentPosition @?= (mainPage, Nothing)
        , testCase
            ( "the present position window shows ownpos in the TSD's layout while POSITION is on and a fix is known, "
                <> "blank where data is not kept"
            )
            $ do
                let linesIn mode place = presentPositionLines mode place Nothing Live Nothing now
                linesIn shown (Just here)
                    @?= Just
                        [ "                               "
                        , "N68 10.39 E024 5.53            "
                        ]
                linesIn shown Nothing @?= Nothing
                linesIn mainPage (Just here) @?= Nothing
        , testCase
            "the present position window gives the fix's accuracy while it is current, and its age once it is not"
            $ do
                let first accuracy freshness age =
                        take 1
                            <$> presentPositionLines
                                shown
                                (Just here)
                                accuracy
                                freshness
                                ((\ago -> addUTCTime (negate ago) now) <$> (age :: Maybe NominalDiffTime))
                                now
                first (Just 12.4) Live Nothing @?= Just [Text.replicate 27 " " <> "±12M"]
                first (Just 1234) Live Nothing @?= Just [Text.replicate 25 " " <> "±1.2KM"]
                fmap (map Text.strip) (first (Just 12) Stale (Just 45)) @?= Just ["LAST 45 S"]
                fmap (map Text.strip) (first Nothing Stale (Just (4 * 60))) @?= Just ["LAST 4 MIN"]
                fmap (map Text.strip) (first Nothing Stale (Just (2 * 3600))) @?= Just ["LAST 2 H"]
        , testCase "the present position window shows on neither the POINT nor the ROUTE sub-page" $ do
            let linesOn subPage =
                    presentPositionLines
                        (MapMode shownPage{subPage})
                        (Just Place{lat = 68, lon = 24})
                        Nothing
                        Live
                        Nothing
                        (UTCTime (fromGregorian 2026 12 7) 0)
            for_
                [ pointPage
                , PointAdd Nothing TypeField
                , PointEdit (Just 1) Nothing
                , PointDelete Nothing Nothing
                , RouteSubPage initialRoutePage
                ]
                $ \subPage -> linesOn subPage @?= Nothing
            assertBool "shows on the SHOW sub-page" (linesOn ShowSubPage /= Nothing)
        ]
  where
    shownPage = initialMapPage{presentPosition = PresentPositionShown}
    shown = MapMode shownPage
    here = Place{lat = 68.17315, lon = 24.0921}
    now = UTCTime (fromGregorian 2026 12 3) (12 * 3600)

waypointStatusTests :: TestTree
waypointStatusTests =
    testGroup
        "the waypoint status window"
        [ testCase "shows the point navigation heads to and its distance" $ do
            waypointStatus mainShown initialNavigation{leg = 1} [1, 2] waypoints (Just here)
                @?= Just
                    WaypointStatus
                        { indexText = "W02"
                        , distance = Just (distanceKm here Place{lon = 24, lat = 68.1})
                        }
            waypointStatus mainShown initialNavigation{direct = Just 1} [2] waypoints Nothing
                @?= Just WaypointStatus{indexText = "W01", distance = Nothing}
        , testCase "shows only on the main page, blank without a destination" $ do
            for_ [pointPage, RouteSubPage initialRoutePage] $ \subPage ->
                waypointStatus (MapMode shownPage{subPage}) initialNavigation [1] waypoints (Just here) @?= Nothing
            -- No point to head to: the window stays, blank.
            waypointStatus mainShown initialNavigation [] waypoints (Just here)
                @?= Just WaypointStatus{indexText = "", distance = Nothing}
        ]
  where
    waypoints = [plain 1 Place{lon = 24, lat = 68}, plain 2 Place{lon = 24, lat = 68.1}]
    here = Place{lon = 24, lat = 68.05}
    shownPage = initialMapPage{waypointData = WaypointDataShown}
    mainShown = MapMode shownPage

showTests :: TestTree
showTests =
    testGroup
        "the SHOW sub-page"
        [ testCase
            ( "SHOW at L1 opens it over the map from the main page and the ROUTE sub-page, boxed while open, and "
                <> "closes it"
            )
            $ do
                (.label) <$> slot (keys (on (RouteSubPage initialRoutePage))).left 0 @?= Just "SHOW"
                [k | Just k <- (keys mainPage).top] @?= []
                slot (keys mainPage).left 0 @?= Just (spec "SHOW" OpensSubPage Plain ToggleShow)
                (.display) <$> slot (keys showPage).left 0 @?= Just Boxed
                press mainPage ToggleShow @?= (showPage, Nothing)
                press showPage ToggleShow @?= (mainPage, Nothing)
                fst (press (on (RouteSubPage initialRoutePage)) ToggleShow) @?= showPage
        , testCase
            ( "FRAME at L3, on at first, and WAYPOINT DATA at L5, off at first, each boxed while shown, and "
                <> "toggling it"
            )
            $ do
                slot (keys showPage).left 2 @?= Just (spec "FRAME" OpensNothing Boxed ToggleBezel)
                slot (keys showPage).left 4 @?= Just (spec "WAYPOINT DATA" OpensNothing Plain ToggleWaypointData)
                let (shown, _) = press showPage ToggleWaypointData
                (mapOf shown).waypointData @?= WaypointDataShown
                (.display) <$> slot (keys shown).left 4 @?= Just Boxed
                fst (press shown ToggleWaypointData) @?= showPage
                let (bare, _) = press showPage ToggleBezel
                (mapOf bare).bezel @?= BezelHidden
                (.display) <$> slot (keys bare).left 2 @?= Just Plain
                fst (press bare ToggleBezel) @?= showPage
        , testCase "GRID at L4, on at first, boxed while shown, and toggling it" $ do
            slot (keys showPage).left 3 @?= Just (spec "GRID" OpensNothing Boxed ToggleGrid)
            let (bare, _) = press showPage ToggleGrid
            (mapOf bare).grid @?= GridHidden
            (.display) <$> slot (keys bare).left 3 @?= Just Plain
            fst (press bare ToggleGrid) @?= showPage
        , testCase "HUE at L6 opens the hue bar in place of the left column, and a tap in it closes it" $ do
            slot (keys showPage).left 5 @?= Just (spec "HUE" OpensNothing Plain OpenHueMenu)
            let (opened, _) = press showPage OpenHueMenu
            opened @?= MapMode initialMapPage{subPage = ShowSubPage, menu = HueMenu}
            (keys opened).left @?= []
            (keys opened).right @?= (keys showPage).right
            press opened CloseMenu @?= (showPage, Nothing)
        , testCase "the right column is the main page's, R4 to R6 empty" $
            (keys showPage).right @?= (keys mainPage).right
        , testCase "POSITION is not on it" $
            assertBool "no POSITION key" ("POSITION" `notElem` [k.label | Just k <- (keys showPage).left])
        , testCase "the waypoint status shows on it, and only while WAYPOINT DATA is on" $ do
            let waypoints = [plain 1 Place{lon = 24, lat = 68}]
                statusIn page = waypointStatus (MapMode page) initialNavigation [1] waypoints Nothing
            statusIn initialMapPage{subPage = ShowSubPage} @?= Nothing
            statusIn initialMapPage{subPage = ShowSubPage, waypointData = WaypointDataShown}
                @?= Just WaypointStatus{indexText = "W01", distance = Nothing}
        , testCase "changing sub-page or page closes an open ZOOM or BRIGHT bar" $ do
            let brightness = MapMode initialMapPage{subPage = ShowSubPage, menu = BrightnessMenu}
                zoom = MapMode initialMapPage{menu = ZoomMenu}
            fst (press brightness ToggleShow) @?= mainPage
            fst (press zoom TogglePoint) @?= on pointPage
            fst (press zoom ToggleShow) @?= showPage
            let route = initialMapPage{subPage = RouteSubPage initialRoutePage}
            fst (press (MapMode route{menu = ZoomMenu}) ToggleRouteMenu) @?= routeMenuOver route
        , testCase "a tap on the map does nothing on it" $
            mapTap showPage @?= Nothing
        ]
  where
    showPage = on ShowSubPage

multipleDeleteTests :: TestTree
multipleDeleteTests =
    testGroup
        "MULTIPLE in the DEL format"
        [ testCase
            ( "MULTIPLE sits at L5 in DEL format, boxed while on; pressing it turns it on, the review ended, and off "
                <> "again"
            )
            $ do
                (keys del).left
                    @?= [ Nothing
                        , Nothing
                        , Nothing
                        , Nothing
                        , Just (spec "MULTIPLE" OpensNothing Plain ToggleMultipleDelete)
                        ]
                (.display) <$> slot (keys many).left 4 @?= Just Boxed
                press del ToggleMultipleDelete @?= (many, Nothing)
                press many ToggleMultipleDelete @?= (on (PointDelete Nothing Nothing), Nothing)
        , testCase "a drag on the map selects, a tap does nothing; outside MULTIPLE a drag moves the map" $ do
            mapDrag many @?= Select
            mapTap many @?= Nothing
            mapDrag del @?= Move
            mapDrag mainPage @?= Move
        , testCase "the points a drag boxed replace those selected before, and are highlighted" $ do
            let one = selectForDelete many (Set.fromList [1, 3])
            one @?= on (PointDelete Nothing (Just (Set.fromList [1, 3])))
            highlighted one @?= Set.fromList [1, 3]
            selectForDelete one (Set.singleton 2) @?= on (PointDelete Nothing (Just (Set.singleton 2)))
            selectForDelete del (Set.singleton 1) @?= del
            highlighted del @?= Set.singleton 2
            highlighted mainPage @?= Set.empty
        , testCase "YES deletes every selected point, from the routes too, and leaves DEL format" $ do
            let (mode, left, routes, navigation) =
                    confirmDelete
                        (on (PointDelete Nothing (Just (Set.fromList [1, 3]))))
                        waypoints
                        (withSequence (withRoute initialRoutes [1, 2, 3]) 3 [3, 2])
                        initialNavigation{leg = 2, direct = Just 3}
            mode @?= on pointPage
            left @?= take 1 (drop 1 waypoints)
            currentRoute routes @?= [2]
            routes.sequences !? 3 @?= Just [2]
            navigation.direct @?= Nothing
        , testCase "YES with none selected deletes nothing; NO leaves DEL format" $ do
            let (mode, left, _, _) = confirmDelete many waypoints initialRoutes initialNavigation
            mode @?= many
            left @?= waypoints
            press many AbortDelete @?= (on pointPage, Nothing)
        , testProperty
            "YES leaves no selected waypoint on the map or in any route, navigation still within the current route"
            $ forAllShrink
                ((,,) <$> listOf (chooseInt (1, 6)) <*> listOf (chooseInt (1, 6)) <*> chooseInt (0, 8))
                (\drawn -> [(r, s, l) | (r, s, l) <- shrink drawn, all (`elem` [1 .. 6]) (r <> s), l >= 0])
            $ \(route, selected, leg) ->
                let points = [plain i Place{lon = 24, lat = 68} | i <- [1 .. 6]]
                    (_, left, routes, navigation) =
                        confirmDelete
                            (on (PointDelete Nothing (Just (Set.fromList selected))))
                            points
                            (withSequence (withRoute initialRoutes route) 1 (reverse route))
                            initialNavigation{leg = min leg (length route)}
                    kept = filter (`notElem` selected)
                in map (.index) left === kept [1 .. 6]
                    .&&. take 2 routes.sequences === [kept route, kept (reverse route)]
                    .&&. navigation.leg === length (kept (take (min leg (length route)) route))
        ]
  where
    del = on (PointDelete (Just 2) Nothing)
    many = on (PointDelete Nothing (Just Set.empty))
    waypoints = [plain i Place{lon = 24, lat = 68 + fromIntegral i / 100} | i <- [1 .. 3 :: Int]]

pointTests :: TestTree
pointTests =
    testGroup
        "the POINT sub-page"
        [ testCase
            ( "POINT> at L1, the reviewed point under it, opens a prompt for a point, boxed while it is open; SHOW is "
                <> "not on the sub-page"
            )
            $ do
                slot (keys point).left 0 @?= Just (spec "POINT>" OpensNothing Plain TogglePointPrompt)
                assertBool "no SHOW key" ("SHOW" `notElem` [k.label | Just k <- (keys point).left])
                (.label) <$> slot (keys (on (PointSubPage (Just 3) NoPointPrompt))).left 0 @?= Just "POINT>\nW03"
                fst (press point TogglePointPrompt) @?= asking
                (.display) <$> slot (keys asking).left 0 @?= Just Boxed
                fst (press asking TogglePointPrompt) @?= point
                statusOf (on (PointSubPage (Just 1) PromptingPoint)) waypoints
                    @?= Just (TextPrompt "POINT:" indexLimit "")
        , testCase "entering a point's index, or its number, reviews it; anything else just closes the prompt" $ do
            for_ ["W03", "w3", " 3 ", "03"] $ \text ->
                enterText asking waypoints text [] @?= (on (PointSubPage (Just 3) NoPointPrompt), waypoints)
            for_ ["W02", "X1", "", "lunch"] $ \text ->
                enterText asking waypoints text [] @?= (point, waypoints)
        , testCase "POINT sits in the bottom row, boxed while the sub-page is open" $ do
            slot (keys mainPage).bottom 1 @?= Just (spec "POINT" OpensSubPage Plain TogglePoint)
            slot (keys point).bottom 1 @?= Just (spec "POINT" OpensSubPage Boxed TogglePoint)
        , testCase "keeps N-UP and the crosshairs where they are" $
            (keys point).right @?= (keys mainPage).right
        , testCase "pressing POINT opens it, and pressing it again closes it" $ do
            let free = MapMode initialMapPage{orientation = FreeOrientation}
                open = MapMode initialMapPage{orientation = FreeOrientation, subPage = pointPage}
            press free TogglePoint @?= (open, Nothing)
            press open TogglePoint @?= (free, Nothing)
        , testCase "POINT opens with the active waypoint under review" $ do
            fst (step mainPage TogglePoint [] (Just 3) 0) @?= on (PointSubPage (Just 3) NoPointPrompt)
            fst (step (on (RouteSubPage initialRoutePage)) TogglePoint [] (Just 3) 0)
                @?= on (PointSubPage (Just 3) NoPointPrompt)
        , testCase "POINT reviews the waypoint navigation heads to, or else the lowest-numbered one, or else none" $ do
            let numbered indexes = [plain index Place{lon = 24, lat = 68} | index <- indexes]
            pointToReview initialNavigation{leg = 1} [3, 2] (numbered [3, 2]) @?= Just 2
            pointToReview initialNavigation{direct = Just 3} [] (numbered [2, 3]) @?= Just 3
            pointToReview initialNavigation [] (numbered [4, 2, 3]) @?= Just 2
            pointToReview initialNavigation{direct = Just 5} [] (numbered [4]) @?= Just 4
            pointToReview initialNavigation [] [] @?= Nothing
        ]
  where
    point = on pointPage
    asking = on (PointSubPage Nothing PromptingPoint)
    waypoints = [plain i Place{lon = 24, lat = 68} | i <- [1, 3]]

addTests :: TestTree
addTests =
    testGroup
        "the ADD format"
        [ testCase "ADD shows at L2 on the POINT sub-page, boxed in ADD format" $ do
            assertBool "no ADD on the main page" (((.label) <$> slot (keys mainPage).left 1) /= Just "ADD")
            slot (keys (on pointPage)).left 1 @?= Just (spec "ADD" OpensNothing Plain ToggleAdd)
            slot (keys add).left 1 @?= Just (spec "ADD" OpensNothing Boxed ToggleAdd)
            (.display) <$> slot (keys add).bottom 1 @?= Just Boxed
        , testCase "pressing ADD enters it, and pressing it again leaves it" $ do
            press (on pointPage) ToggleAdd @?= (add, Nothing)
            press add ToggleAdd @?= (on pointPage, Nothing)
        , testCase "pressing POINT in ADD format closes the sub-page" $
            press add TogglePoint @?= (mainPage, Nothing)
        , testCase "shows the index the next waypoint will get" $ do
            let one = [plain 1 Place{lon = 24.1, lat = 68.0}]
            statusOf add one @?= Just (StatusLine "W02")
            statusOf (on pointPage) one @?= Nothing
        ]
  where
    add = on (PointAdd Nothing TypeField)

deleteTests :: TestTree
deleteTests =
    testGroup
        "the DEL format"
        [ testCase "DEL sits at L4 on the POINT sub-page, reviewing or not" $
            for_ [Nothing, Just 1] $ \reviewing -> do
                let left = (keys (on (PointSubPage reviewing NoPointPrompt))).left
                slot left 3 @?= Just (spec "DEL" OpensNothing Plain OpenDelete)
                left !? 4 @?= Just Nothing
        , testCase "pressing DEL enters it, keeping the reviewed waypoint, if any" $
            for_ [Nothing, Just 1] $ \reviewing ->
                press (on (PointSubPage reviewing NoPointPrompt)) OpenDelete
                    @?= (on (PointDelete reviewing Nothing), Nothing)
        , testCase "its YES and NO menu takes L3 and L4; no other left key shows but MULTIPLE" $
            [k.label | Just k <- (keys (on (PointDelete Nothing Nothing))).left] @?= ["MULTIPLE"]
        , testCase "NO leaves it, keeping the reviewed waypoint" $
            press (on (PointDelete (Just 1) Nothing)) AbortDelete
                @?= (on (PointSubPage (Just 1) NoPointPrompt), Nothing)
        , testCase "YES deletes the reviewed waypoint, from every route too, and leaves it" $ do
            let (mode, waypoints, routes, navigation) =
                    confirmDelete
                        (on (PointDelete (Just 1) Nothing))
                        [lunch, kyla]
                        (withSequence (withRoute initialRoutes [2, 1, 2]) 3 [1, 2])
                        initialNavigation{leg = 2, direct = Just 1}
            mode @?= on pointPage
            waypoints @?= [kyla]
            currentRoute routes @?= [2, 2]
            routes.sequences !? 3 @?= Just [2]
            navigation @?= initialNavigation{leg = 1}
        , testCase "YES does nothing while no waypoint is reviewed" $ do
            let (mode, waypoints, routes, _) =
                    confirmDelete
                        (on (PointDelete Nothing Nothing))
                        [lunch]
                        (withRoute initialRoutes [1])
                        initialNavigation
            mode @?= on (PointDelete Nothing Nothing)
            waypoints @?= [lunch]
            currentRoute routes @?= [1]
        , testCase "a tap on a waypoint reviews it, shown in the status window" $ do
            let deleting = on (PointDelete Nothing Nothing)
                reviewing = review deleting (Just 1)
            mapTap deleting @?= Just ReviewWaypoint
            reviewing @?= on (PointDelete (Just 1) Nothing)
            reviewed reviewing @?= Just 1
            statusOf reviewing [lunch] @?= Just (fullReview lunch Nothing)
            review reviewing (Just 1) @?= deleting
        , testCase "pressing POINT closes the sub-page" $
            press (on (PointDelete (Just 1) Nothing)) TogglePoint @?= (mainPage, Nothing)
        ]
  where
    lunch = named 1 Place{lon = 24.0921, lat = 68.17315} "LUNCH"
    kyla = plain 2 Place{lon = 24.0, lat = 68.0}

reviewTests :: TestTree
reviewTests =
    testGroup
        "reviewing a waypoint"
        [ testCase "a tap on it reviews it, and a tap clear of every waypoint stops" $ do
            let reviewing = review (on pointPage) (Just 1)
            reviewing @?= on (PointSubPage (Just 1) NoPointPrompt)
            review reviewing Nothing @?= on pointPage
        , testCase "a second tap on it stops" $
            review (on (PointSubPage (Just 1) NoPointPrompt)) (Just 1) @?= on pointPage
        , testCase "shows it in the status window" $
            status utc (on (PointSubPage (Just 1) NoPointPrompt)) [lunch] (Just here) date [] initialNavigation
                @?= Just (fullReview lunch (Just here))
        , testCase
            ( "on the ROUTE sub-page, shows the cut-down review, measuring a route point ahead along the route; on "
                <> "the POINT sub-page, the full review, straight"
            )
            $ do
                let start = plain 2 Place{lon = 24, lat = 68}
                    reviewIn subPage = status utc (on subPage) [lunch, start] (Just here) date [2, 1] initialNavigation
                reviewIn (RouteSubPage initialRoutePage{reviewing = Just 1})
                    @?= Just
                        ( PointReview . Text.intercalate "\n" $
                            routeReviewLines utc lunch (Just here) date [start.position]
                        )
                reviewIn (PointSubPage (Just 1) NoPointPrompt) @?= Just (fullReview lunch (Just here))
        , testCase "marks it reviewed" $ do
            reviewed (on (PointSubPage (Just 1) NoPointPrompt)) @?= Just 1
            reviewed (on pointPage) @?= Nothing
        , testCase "ends on entering ADD format or closing the sub-page" $ do
            let reviewing = on (PointSubPage (Just 1) NoPointPrompt)
            fst (press reviewing ToggleAdd) @?= on (PointAdd Nothing TypeField)
            fst (press reviewing TogglePoint) @?= mainPage
        ]
  where
    lunch = named 1 Place{lon = 24.0921, lat = 68.17315} "LUNCH"
    here = Place{lon = 24.0921, lat = 68.0921}

editTests :: TestTree
editTests =
    testGroup
        "the EDIT format"
        [ testCase "EDIT at L3 on the POINT sub-page enters it, boxed, and leaves it, the review kept" $ do
            slot (keys point).left 2 @?= Just (spec "EDIT" OpensNothing Plain ToggleEdit)
            fst (press point ToggleEdit) @?= edit
            (.display) <$> slot (keys edit).left 2 @?= Just Boxed
            fst (press edit ToggleEdit) @?= point
            mapTap edit @?= Just ReviewWaypoint
            review edit (Just 2) @?= on (PointEdit (Just 2) Nothing)
            (.display) <$> slot (keys edit).bottom 1 @?= Just Boxed
        , testCase
            ( "TYPE> at L1, the reviewed point's type under it, prompts for its type, then its label, staying in "
                <> "EDIT format"
            )
            $ do
                slot (softKeys edit one Set.empty).left 0
                    @?= Just (spec "TYPE>\nWAYPOINT" OpensNothing Plain EditType)
                let (typing, _) = press edit EditType
                typing @?= on (PointEdit (Just 1) (Just TypeField))
                (.display) <$> slot (softKeys typing one Set.empty).left 0 @?= Just Boxed
                mapTap typing @?= Nothing
                statusOf typing one @?= Just (ChoicePrompt "W01 TYPE:" typeChoices)
                let (labeling, retyped) = choose typing one (fromEnum Rest)
                map (.pointType) retyped @?= [Rest]
                statusOf labeling retyped @?= Just (TextPrompt "W01 LABEL:" labelLimit "LUNCH")
                let (done, renamed) = enterText labeling retyped "dinner" []
                done @?= edit
                map (.label) renamed @?= [Just "DINNER"]
                map (.pointType) renamed @?= [Rest]
        , testCase "TYPE> does nothing with no point reviewed" $ do
            let none = on (PointEdit Nothing Nothing)
            fst (press none EditType) @?= none
            (.label) <$> slot (keys none).left 0 @?= Just "TYPE>"
        ]
  where
    one = [named 1 Place{lon = 24.1, lat = 68.0} "LUNCH"]
    point = on (PointSubPage (Just 1) NoPointPrompt)
    edit = on (PointEdit (Just 1) Nothing)

dropTests :: TestTree
dropTests =
    testGroup
        "dropping a waypoint"
        [ testCase "adds it and prompts for its type, the types listed" $ do
            let (mode, waypoints) = dropWaypoint (on (PointAdd Nothing TypeField)) one here
            map indexText waypoints @?= ["W01", "W02"]
            mode @?= on (PointAdd (Just 2) TypeField)
            statusOf mode waypoints @?= Just (ChoicePrompt "W02 TYPE:" typeChoices)
        , testCase "choosing a type sets it and prompts for the label" $ do
            let (mode, waypoints) = choose (on (PointAdd (Just 1) TypeField)) one (fromEnum Night)
            map (.pointType) waypoints @?= [Night]
            mode @?= on (PointAdd (Just 1) LabelField)
            statusOf mode waypoints @?= Just (TextPrompt "W01 LABEL:" labelLimit "")
        , testCase "arms no tap while the prompt is up" $
            mapTap (on (PointAdd (Just 1) TypeField)) @?= Nothing
        , testCase "entering the label names it and leaves ADD format" $ do
            let (mode, waypoints) = enterText (on (PointAdd (Just 1) LabelField)) one "lunch" []
            mode @?= on pointPage
            map mapText waypoints @?= ["LUNCH"]
        , testCase "leaving ADD format closes the prompt, the waypoint unnamed" $
            press (on (PointAdd (Just 1) TypeField)) ToggleAdd @?= (on pointPage, Nothing)
        ]
  where
    here = Place{lon = 24.1, lat = 68.0}
    one = [plain 1 here]
