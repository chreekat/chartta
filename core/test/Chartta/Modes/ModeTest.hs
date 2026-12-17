module Chartta.Modes.ModeTest (tests) where

import Chartta.Geo (Place (..), distanceKm)
import Chartta.Modes.Mode
import Chartta.Points.Review (reviewLines, routeReviewLines)
import Chartta.Points.Waypoint
    ( PointType (..)
    , Waypoint (..)
    , addWaypoint
    , indexLimit
    , indexText
    , labelLimit
    , mapText
    )
import Chartta.Routes.Navigation (Navigation (..), initialNavigation)
import Chartta.Routes.Route (Routes (..), currentRoute, initialRoutes, withCurrent, withRoute, withSequence)
import Chartta.Tracking (Freshness (..))
import Control.Monad (join)
import Data.Foldable (for_)
import Data.List (nub, sort, (!?))
import Data.Maybe (fromMaybe, listToMaybe)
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
        , routeMenuTests
        , pointMenuTests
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
        , routeTests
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

routeTests :: TestTree
routeTests =
    testGroup
        "the ROUTE sub-page"
        [ testCase
            ( "with a peek, the route window holds that many more entries past each end, none beyond the route; its "
                <> "scroll stops with END at the top"
            )
            $ do
                labels <$> routeWindow rte [1, 2, 3, 4, 5] initialNavigation "A" 1
                    @?= Just [Just "W05", Just "W04", Just "W03", Just "W02", Just "W01", Nothing]
                listScroll rte [1, 2, 3, 4, 5] 0 @?= Just ListScroll{at = 0, last = 2}
        , testCase
            ( "POINT at B2 and ROUTE at B3 in the bottom row, ROUTE boxed while open, and pressing it switches "
                <> "between them"
            )
            $ do
                map (fmap (.label)) (keys mainPage).bottom @?= [Nothing, Just "POINT", Just "ROUTE", Nothing]
                slot (keys rte).bottom 2 @?= Just (spec "ROUTE" OpensSubPage Boxed ToggleRoute)
                (.display) <$> slot (keys rte).bottom 1 @?= Just Plain
                press mainPage ToggleRoute @?= (rte, Nothing)
                press rte ToggleRoute @?= (mainPage, Nothing)
                press (on pointPage) ToggleRoute @?= (rte, Nothing)
                press add TogglePoint @?= (on pointPage, Nothing)
        , testCase "ADD at L2, DRAW at L3, DEL at L4 and DIR at L5, each boxed in its format" $ do
            take 4 (drop 1 (keys rte).left)
                @?= [ Just (spec "ADD" OpensNothing Plain ToggleAdd)
                    , Just (spec "DRAW" OpensNothing Plain ToggleRouteDraw)
                    , Just (spec "DEL" OpensNothing Plain ToggleRouteDelete)
                    , Just (spec "DIR" OpensNothing Plain ToggleRouteDirect)
                    ]
            (.display) <$> slot (keys add).left 1 @?= Just Boxed
            (.display) <$> slot (keys del).left 3 @?= Just Boxed
            (.display) <$> slot (keys draw).left 2 @?= Just Boxed
            (.display) <$> slot (keys dir).left 4 @?= Just Boxed
        , testCase "DRAW enters its format and leaves it, one format at a time, ending the review" $ do
            fst (press rte ToggleRouteDraw) @?= draw
            fst (press draw ToggleRouteDraw) @?= rte
            fst (press add ToggleRouteDraw) @?= draw
            fst (press draw ToggleAdd) @?= add
            fst (press (review rte (Just 2)) ToggleRouteDraw) @?= draw
        , testCase "in DRAW format, the status window shows the next index" $
            statusOf draw waypoints @?= Just (StatusLine "W07")
        , testCase
            "in DRAW format, a tap clear of every waypoint drops one there at the route's end, staying in DRAW format"
            $ do
                let here = Place{lon = 24.5, lat = 68.5}
                mapTap draw @?= Just DrawPoint
                drawPoint draw waypoints [1, 2] here Nothing @?= (draw, addWaypoint waypoints here, [1, 2, 7])
        , testCase "in DRAW format, a tap on a waypoint puts it at the route's end, adding no waypoint" $
            drawPoint draw waypoints [1, 2] Place{lon = 24, lat = 68} (Just 1) @?= (draw, waypoints, [1, 2, 1])
        , testCase "in DRAW format, a tap on the route's last point does nothing" $
            drawPoint draw waypoints [1, 2] Place{lon = 24, lat = 68} (Just 2) @?= (draw, waypoints, [1, 2])
        , testCase "in DRAW format, the route window keeps the route's end in view" $ do
            let (mode, _, route) = drawPoint draw waypoints [1, 2, 3, 4] Place{lon = 24, lat = 68} (Just 5)
            take 2 . labels <$> window mode route @?= Just [Just "END", Just "W05"]
        , testCase "ADD and DEL each enter their format and leave it, one at a time" $ do
            fst (press rte ToggleAdd) @?= add
            fst (press add ToggleAdd) @?= rte
            fst (press rte ToggleRouteDelete) @?= del
            fst (press del ToggleRouteDelete) @?= rte
            fst (press add ToggleRouteDelete) @?= del
            fst (press del ToggleAdd) @?= add
        , testCase "the right column has only the scroll arrows, at R1 and R6" $
            map (fmap (.label)) (keys rte).right
                @?= [Just pagingUp, Nothing, Nothing, Nothing, Nothing, Just pagingDown]
        , testCase
            "the route window lists the route from R5 up, the first point at the bottom, the reviewed point boxed"
            $ do
                routeWindow (on (RouteSubPage initialRoutePage{reviewing = Just 2})) [1, 2] initialNavigation "B" 0
                    @?= Just
                        RouteWindow
                            { title = "B"
                            , rows =
                                [ Nothing
                                , Just (endRow Disabled 2)
                                , Just RouteRow{label = "W02", display = Boxed, underline = NotUnderlined, position = 1}
                                , Just RouteRow{label = "W01", display = Plain, underline = Underlined, position = 0}
                                ]
                            }
                routeWindow mainPage [1] initialNavigation "A" 0 @?= Nothing
        , testCase "the point navigation heads to is underlined" $ do
            let underlines navigation =
                    maybe [] (map (fmap (.underline)) . (.rows)) (routeWindow rte [1, 2, 3] navigation "A" 0)
            underlines initialNavigation{leg = 1}
                @?= [Just NotUnderlined, Just NotUnderlined, Just Underlined, Just NotUnderlined]
            underlines initialNavigation{direct = Just 3}
                @?= [Just NotUnderlined, Just Underlined, Just NotUnderlined, Just NotUnderlined]
            underlines initialNavigation{direct = Just 4}
                @?= [Just NotUnderlined, Just NotUnderlined, Just NotUnderlined, Just NotUnderlined]
        , testCase "END follows the last point, disabled but in ADD format with a point chosen" $ do
            let bottom mode = (window mode [] >>= listToMaybe . reverse . (.rows)) >>= id
            (.display) <$> bottom rte @?= Just Disabled
            (.display) <$> bottom add @?= Just Disabled
            bottom (review add (Just 1))
                @?= Just RouteRow{label = "END", display = Plain, underline = NotUnderlined, position = 0}
            ((labels <$> window add [1]) >>= (!? 2)) @?= Just (Just "END")
        , testCase "entering ADD format with the last point in view scrolls to END" $ do
            let route = [1, 2, 3, 4]
                top mode over = take 1 . labels <$> window mode over
            top (fst (step rte ToggleAdd route Nothing 0)) route @?= Just [Just "END"]
            top (fst (step rte ToggleAdd (route <> [5]) Nothing 0)) route @?= Just [Just "W04"]
        , testCase "swipes scroll the window through the route, no further" $ do
            let route = [1, 2, 3, 4, 5]
                swipe mode action = fst (step mode action route Nothing 0)
                forward = swipe rte ScrollRouteForward
                withEnd = swipe forward ScrollRouteForward
            labels <$> window forward route @?= Just [Just "W05", Just "W04", Just "W03", Just "W02"]
            swipe forward ScrollRouteBack @?= rte
            swipe rte ScrollRouteBack @?= rte
            swipe withEnd ScrollRouteForward @?= withEnd
            take 1 . labels <$> window withEnd route @?= Just [Just "END"]
        , testCase
            ( "the arrows at R1 and R6 go to the next or previous page of four from wherever a swipe left the "
                <> "window, no further than the ends"
            )
            $ do
                let route = [1 .. 9]
                    shown mode = labels <$> window mode route
                    go mode action = fst (step mode action route Nothing 0)
                    right = [k.action | Just k <- (keys rte).right]
                (forward, back) <- case right of
                    [up, down] -> pure (up, down)
                    _ -> fail "the right column has other keys than the two arrows"
                let second = go rte forward
                    swiped = go rte ScrollRouteForward
                    final = go second forward
                    page = Just [Just "W08", Just "W07", Just "W06", Just "W05"]
                shown second @?= page
                shown (go swiped forward) @?= page
                shown final @?= Just [Just "END", Just "W09", Just "W08", Just "W07"]
                go final forward @?= final
                shown (go final back) @?= page
                shown (go swiped back) @?= shown rte
                go rte back @?= rte
        , testCase
            ( "outside a format, a tap reviews a route point, or a direct route's point, shown in the status window; "
                <> "a tap on any other waypoint does nothing, and one clear of every waypoint ends the review"
            )
            $ do
                let route = [1, 2]
                    reviewing = pickOnRoute rte route initialNavigation (Just 2)
                mapTap rte @?= Just PickOnRoute
                reviewed reviewing @?= Just 2
                status utc reviewing waypoints Nothing date route initialNavigation
                    @?= Just
                        ( PointReview . Text.intercalate "\n" $
                            routeReviewLines utc (plain 2 Place{lon = 24, lat = 68}) Nothing date []
                        )
                reviewed (pickOnRoute rte route initialNavigation{direct = Just 5} (Just 5)) @?= Just 5
                pickOnRoute reviewing route initialNavigation (Just 5) @?= reviewing
                pickOnRoute reviewing route initialNavigation Nothing @?= rte
        , testCase
            ( "in ADD format, a tap chooses a waypoint off the route to add, its label highlighted and END enabled, "
                <> "with no review; a tap on a route point does nothing"
            )
            $ do
                let route = [1, 2]
                    choosing = pickOnRoute add route initialNavigation (Just 3)
                mapTap add @?= Just PickOnRoute
                highlighted choosing @?= Set.singleton 3
                (window choosing route >>= (!? 1) . (.rows)) @?= Just (Just (endRow Plain 2))
                status utc choosing waypoints Nothing date route initialNavigation @?= Nothing
                pickOnRoute choosing route initialNavigation (Just 1) @?= choosing
                pickOnRoute add route initialNavigation (Just 2) @?= add
        , testCase
            "in ADD format, POINT> at L1, the chosen point under it, opens a prompt for a point, boxed while it is open"
            $ do
                slot (keys add).left 0 @?= Just (spec "POINT>" OpensNothing Plain TogglePointPrompt)
                let chosen = on (RouteSubPage initialRoutePage{format = AddFormat, reviewing = Just 3})
                (.label) <$> slot (keys chosen).left 0 @?= Just "POINT>\nW03"
                fst (press add TogglePointPrompt) @?= asking
                (.display) <$> slot (keys asking).left 0 @?= Just Boxed
                fst (press asking TogglePointPrompt) @?= add
                statusOf asking waypoints @?= Just (TextPrompt "POINT:" indexLimit "")
        , testCase
            ( "in ADD format, entering the index of a waypoint off the route chooses it; one on the route, or naming "
                <> "none, just closes the prompt"
            )
            $ do
                let route = [1, 2]
                for_ ["W03", "w3", "3"] $ \text ->
                    enterText asking waypoints text route
                        @?= (on (RouteSubPage initialRoutePage{format = AddFormat, reviewing = Just 3}), waypoints)
                for_ ["W02", "W09", "lunch"] $ \text ->
                    enterText asking waypoints text route @?= (add, waypoints)
        , testCase "entering or leaving ADD format ends the review or the choice" $ do
            fst (press (review rte (Just 1)) ToggleAdd) @?= add
            fst (press (review add (Just 3)) ToggleAdd) @?= rte
            fst (press (review add (Just 3)) ToggleRouteDelete) @?= del
            fst (press (review rte (Just 1)) ToggleRouteDelete) @?= review del (Just 1)
        , testCase
            ( "in ADD format, a route slot takes the chosen waypoint, the point there moving one later, staying in "
                <> "ADD format"
            )
            $ do
                let reviewing = pickOnRoute add [1, 2] initialNavigation (Just 3)
                edit (pressRouteSlot reviewing [1, 2] initialNavigation 2) @?= (add, [1, 2, 3])
                edit (pressRouteSlot reviewing [1, 2] initialNavigation 0) @?= (add, [3, 1, 2])
                edit (pressRouteSlot add [1, 2] initialNavigation 2) @?= (add, [1, 2])
        , testCase "outside a format, a route slot reviews its point" $
            fst (edit (pressRouteSlot rte [1, 2] initialNavigation 1)) @?= review rte (Just 2)
        , testCase
            ( "in DEL format, a route slot or a tap on a route point takes the point out of the route, staying in "
                <> "DEL format; END does nothing"
            )
            $ do
                edit (pressRouteSlot del [1, 2, 1] initialNavigation 2) @?= (del, [1, 2])
                edit (pressRouteSlot del [1, 2] initialNavigation 2) @?= (del, [1, 2])
                mapTap del @?= Just LeaveRoute
                edit (leaveRouteAt del [1, 2, 1] initialNavigation 1) @?= (del, [2])
        , testCase "DIR enters DIR format and leaves it, as does leaving the sub-page" $ do
            fst (press rte ToggleRouteDirect) @?= dir
            fst (press dir ToggleRouteDirect) @?= rte
            fst (press (fst (press dir ToggleRoute)) ToggleRoute) @?= rte
        , testCase
            ( "in DIR format, a tap on any waypoint, or a route slot, sets a direct route to its point and leaves "
                <> "DIR format"
            )
            $ do
                let navigation = initialNavigation{leg = 1}
                mapTap dir @?= Just DirectTo
                directTo dir navigation 4 @?= (rte, initialNavigation{leg = 1, direct = Just 4})
                pressRouteSlot dir [1, 2] navigation 0 @?= (rte, [1, 2], initialNavigation{leg = 1, direct = Just 1})
        , testCase "route edits keep navigation heading to the same point" $ do
            let navigation = initialNavigation{leg = 1}
                heading (_, _, next) = next
            heading (pressRouteSlot (review add (Just 3)) [1, 2] navigation 0) @?= initialNavigation{leg = 2}
            heading (pressRouteSlot del [1, 2, 3] initialNavigation{leg = 2} 0) @?= navigation
            heading (leaveRouteAt del [1, 2, 1, 3] initialNavigation{leg = 3} 1) @?= navigation
        , testCase "in DEL format, a tap on a point off the route stays in DEL format" $
            edit (leaveRouteAt del [1, 2] initialNavigation 3) @?= (del, [1, 2])
        , testProperty
            ( "the route window holds its four slots and the peek at each end, its rows' positions running down "
                <> "from the top, none beyond END"
            )
            $ forAllShrink
                ((,,) <$> listOf (chooseInt (1, 9)) <*> chooseInt (0, 12) <*> chooseInt (0, 3))
                (\drawn -> [(r, s, p) | (r, s, p) <- shrink drawn, all (> 0) r, s >= 0, p >= 0])
            $ \(route, swipes, peek) ->
                let swipe mode = fst (step mode ScrollRouteForward route Nothing 0)
                    rows = maybe [] (.rows) (routeWindow (iterate swipe rte !! swipes) route initialNavigation "A" peek)
                    positions = [row.position | Just row <- rows]
                in length rows === 4 + 2 * peek
                    .&&. zipWith (-) positions (drop 1 positions) === replicate (length positions - 1) 1
                    .&&. filter (\position -> position < 0 || position > length route) positions === []
        ]
  where
    rte = on (RouteSubPage initialRoutePage)
    add = on (RouteSubPage initialRoutePage{format = AddFormat})
    del = on (RouteSubPage initialRoutePage{format = DeleteFormat})
    dir = on (RouteSubPage initialRoutePage{format = DirectFormat})
    draw = on (RouteSubPage initialRoutePage{format = DrawFormat})
    asking = on (RouteSubPage initialRoutePage{format = AddFormat, prompt = PromptingPoint})
    waypoints = [plain i Place{lon = 24, lat = 68} | i <- [1 .. 6]]
    window mode route = routeWindow mode route initialNavigation "A" 0
    labels :: RouteWindow -> [Maybe Text]
    labels = map (fmap (.label)) . (.rows)
    edit (mode, route, _) = (mode, route)
    endRow display position = RouteRow{label = "END", display, underline = NotUnderlined, position}

routeMenuTests :: TestTree
routeMenuTests =
    testGroup
        "the route menu (RTM)"
        [ testCase "RTM at B4 on the ROUTE sub-page opens it, a page of its own" $ do
            slot (keys (MapMode rte)).bottom 3 @?= Just (spec "RT MENU" OpensSubPage Plain ToggleRouteMenu)
            (keys mainPage).bottom !? 3 @?= Just Nothing
            press (MapMode rte) ToggleRouteMenu @?= (rtm, Nothing)
        , testCase
            ( "its keys: the page arrows at B1 and B2, ROUTE boxed at partial intensity, RTM boxed, REVERSE ROUTE at "
                <> "R5, no others"
            )
            $ do
                let shown = keys rtm
                take 2 shown.bottom
                    @?= [ Just (spec pagingBack OpensNothing Plain PageRoutesBack)
                        , Just (spec pagingForward OpensNothing Plain PageRoutesForward)
                        ]
                slot shown.bottom 2 @?= Just (spec "ROUTE" OpensSubPage Partial ToggleRoute)
                (.display) <$> slot shown.bottom 3 @?= Just Boxed
                [k | Just k <- shown.top] @?= []
                [k | Just k <- shown.left] @?= []
                shown.right
                    @?= [ Nothing
                        , Nothing
                        , Nothing
                        , Nothing
                        , Just (spec "REVERSE\nROUTE" OpensNothing Plain ReverseRoute)
                        ]
        , testCase "RTM returns to the ROUTE sub-page, and ROUTE to the main page, the map as it was" $ do
            press rtm ToggleRouteMenu @?= (MapMode rte, Nothing)
            press rtm ToggleRoute @?= (MapMode initialMapPage{orientation = FreeOrientation}, Nothing)
        , testCase "NEW and DELETE choose what a press on a route does, NEW first" $ do
            let (deleting, _) = press rtm SelectDeleteRoute
            fst (press (MapMode rte) ToggleRouteMenu) @?= menuIn NewRoute Nothing
            deleting @?= menuIn DeleteRoute Nothing
            press deleting SelectNewRoute @?= (rtm, Nothing)
        , testCase
            ( "each route's box has PTS over its count and KM over its length, whole meters under 200 m, held at 999 "
                <> "and 999.9, and nothing without points"
            )
            $ do
                -- A tenth of a degree of latitude is about 11.1 km.
                let north :: Int -> Double -> [Place]
                    north n by = [Place{lat = 68 + fromIntegral i * by, lon = 24} | i <- [0 .. n - 1]]
                routeStats (north 3 0.1) @?= ["PTS", "3", "", "KM", "22.2"]
                routeStats (north 2 0.001) @?= ["PTS", "2", "", "M", "111"]
                routeStats (north 1000 0.1) @?= ["PTS", "999", "", "KM", "999.9"]
                routeStats [] @?= []
                let waypoints = zipWith plain [1 ..] (north 2 0.1)
                    columns = routeMenu rtm (withRoute initialRoutes [1, 2]) waypoints 0
                map (fmap (.stats)) . take 2 <$> columns @?= Just [Just (routeStats (north 2 0.1)), Just []]
        , testCase
            ( "with a peek, holds that many more routes past each end, none beyond A or L; its scroll stops with L at "
                <> "the right"
            )
            $ do
                map (fmap (.name)) <$> routeMenu rtm initialRoutes [] 1
                    @?= Just [Nothing, Just "A", Just "B", Just "C", Just "D", Just "E"]
                listScroll rtm [] 0 @?= Just ListScroll{at = 0, last = 8}
        , testCase "the preview shows the current route's waypoints, only on the route menu" $ do
            let first = plain 1 Place{lat = 68, lon = 24}
                second = plain 2 Place{lat = 68.1, lon = 24}
                routes = withRoute initialRoutes [2, 1]
            routePreview rtm routes [first, second] @?= Just [second, first]
            routePreview (MapMode rte) routes [first, second] @?= Nothing
        , testCase "lists four routes at a time, the current boxed; swipes scroll through all twelve, no further" $ do
            let routes = withCurrent (withSequence initialRoutes 1 [1, 2, 3, 4, 5, 6, 7]) 1
                columns = routeMenu rtm routes [] 0
                swiped = iterate (\mode -> fst (press mode ScrollRoutesForward)) rtm !! 10
            names rtm routes @?= Just [Just "A", Just "B", Just "C", Just "D"]
            map (fmap (.display)) . take 2 <$> columns @?= Just [Just Plain, Just Boxed]
            names swiped routes @?= Just [Just "I", Just "J", Just "K", Just "L"]
            fst (press rtm ScrollRoutesBack) @?= rtm
            routeMenu (MapMode rte) routes [] 0 @?= Nothing
        , testCase
            ( "the page arrows go to the next or previous page start, A, E or I, from wherever a swipe left it, and "
                <> "stop at the ends; PAGE counts the page started at or before the first route shown"
            )
            $ do
                let go mode action = fst (press mode action)
                    second = go rtm PageRoutesForward
                    swiped = go rtm ScrollRoutesForward
                    final = go second PageRoutesForward
                routeMenuPage rtm @?= Just MenuPage{page = 1, pages = 3}
                names second initialRoutes @?= Just [Just "E", Just "F", Just "G", Just "H"]
                routeMenuPage second @?= Just MenuPage{page = 2, pages = 3}
                routeMenuPage swiped @?= Just MenuPage{page = 1, pages = 3}
                names (go swiped PageRoutesForward) initialRoutes @?= Just [Just "E", Just "F", Just "G", Just "H"]
                names (go swiped PageRoutesBack) initialRoutes @?= Just [Just "A", Just "B", Just "C", Just "D"]
                names final initialRoutes @?= Just [Just "I", Just "J", Just "K", Just "L"]
                go final PageRoutesForward @?= final
                go rtm PageRoutesBack @?= rtm
        , testCase
            ( "in NEW, a press on a route makes it current, navigation starting at its first point, a direct route "
                <> "ending, even on the current route"
            )
            $ do
                let origin = Just Place{lon = 24, lat = 68}
                    going = Navigation{leg = 1, direct = Just 2, origin}
                    routes = withRoute initialRoutes [1, 2]
                    (mode, other, navigation) = pressRouteMenu rtm routes going 3
                    (_, _, again) = pressRouteMenu rtm routes going routes.current
                mode @?= rtm
                other.current @?= 3
                take 1 other.sequences @?= [[1, 2]]
                navigation @?= Navigation{leg = 0, direct = Nothing, origin}
                again @?= Navigation{leg = 0, direct = Nothing, origin}
        , testCase "in DELETE, a press on a route chooses it, boxed in place of the current, for YES or NO" $ do
            let deleting = menuIn DeleteRoute Nothing
                routes = withRoute initialRoutes [1, 2]
                (chosen, same, navigation) = pressRouteMenu deleting routes initialNavigation{leg = 1} 2
                columns = routeMenu chosen routes [] 0
            map (fmap (.display)) . take 1 <$> routeMenu deleting routes [] 0 @?= Just [Just Boxed]
            chosen @?= menuIn DeleteRoute (Just 2)
            same @?= routes
            navigation @?= initialNavigation{leg = 1}
            map (fmap (.display)) <$> columns @?= Just [Just Plain, Just Plain, Just Boxed, Just Plain]
            map (fmap (.current)) <$> columns
                @?= Just [Just CurrentRoute, Just OtherRoute, Just OtherRoute, Just OtherRoute]
        , testCase "YES empties the chosen route, navigation following; NO keeps it; either goes back to NEW" $ do
            let chosen = menuIn DeleteRoute (Just 0)
                (mode, routes, navigation) =
                    confirmRouteDelete
                        chosen
                        (withSequence (withRoute initialRoutes [1, 2]) 2 [3])
                        initialNavigation{leg = 1}
                (_, _, other) =
                    confirmRouteDelete
                        (menuIn DeleteRoute (Just 2))
                        (withRoute initialRoutes [1, 2])
                        initialNavigation{leg = 1}
            mode @?= rtm
            currentRoute routes @?= []
            routes.sequences !? 2 @?= Just [3]
            navigation @?= initialNavigation
            other @?= initialNavigation{leg = 1}
            press chosen AbortRouteDelete @?= (rtm, Nothing)
        , testCase "REVERSE ROUTE turns the current route around, navigation heading to the same point" $ do
            let (routes, navigation) =
                    reverseRoute (withSequence (withRoute initialRoutes [1, 2, 3]) 1 [4, 5]) initialNavigation{leg = 2}
            currentRoute routes @?= [3, 2, 1]
            routes.sequences !? 1 @?= Just [4, 5]
            navigation @?= initialNavigation{leg = 0}
        ]
  where
    rte = initialMapPage{orientation = FreeOrientation, subPage = RouteSubPage initialRoutePage}
    rtm = routeMenuOver rte
    menuIn select deleting = RouteMenuMode RouteMenu{map = rte, select, scroll = 0, deleting}
    names mode routes = map (fmap (.name)) <$> routeMenu mode routes [] 0

pointMenuTests :: TestTree
pointMenuTests =
    testGroup
        "the point menu (PT MENU)"
        [ testCase
            ( "with a peek, holds that many more waypoints past each end, none beyond the list; its scroll goes to "
                <> "the last page start"
            )
            $ do
                map (fmap (.index)) <$> pointMenu utc ptm (numbered 8) Nothing date 1
                    @?= Just [Nothing, Just 1, Just 2, Just 3, Just 4, Just 5, Just 6, Just 7]
                listScroll ptm [] 8 @?= Just ListScroll{at = 0, last = 6}
        , testCase "PT MENU at B4 on the POINT sub-page opens it, a page of its own" $ do
            for_ [pointPage, PointAdd Nothing TypeField, PointEdit Nothing Nothing, PointDelete Nothing Nothing] $
                \subPage -> do
                    let page = point{subPage}
                    slot (keys (MapMode page)).bottom 3
                        @?= Just (spec "PT MENU" OpensSubPage Plain TogglePointMenu)
                    fst (press (MapMode page) TogglePointMenu) @?= menuOver page 0 Nothing
            (keys mainPage).bottom !? 3 @?= Just Nothing
        , testCase
            "its keys: the page arrows at T1 and T2, POINT boxed at partial intensity, PT MENU boxed, no others"
            $ do
                let shown = keys ptm
                shown.top
                    @?= [ Just (spec pagingBack OpensNothing Plain PagePointsBack)
                        , Just (spec pagingForward OpensNothing Plain PagePointsForward)
                        , Nothing
                        , Nothing
                        ]
                shown.bottom
                    @?= [ Nothing
                        , Just (spec "POINT" OpensSubPage Partial TogglePoint)
                        , Nothing
                        , Just (spec "PT MENU" OpensSubPage Boxed TogglePointMenu)
                        ]
                [k | Just k <- shown.left] @?= []
                [k | Just k <- shown.right] @?= []
        , testCase "PT MENU returns to the POINT sub-page, and POINT to the main page, the map as it was" $ do
            press ptm TogglePointMenu @?= (MapMode point, Nothing)
            press ptm TogglePoint @?= (MapMode initialMapPage{orientation = FreeOrientation}, Nothing)
        , testCase
            ( "lists the waypoints six at a time by index: index, type code, label and coordinates; empty rows "
                <> "after the last"
            )
            $ do
                let waypoints =
                        [ Waypoint
                            { index = 2
                            , position = Place{lat = 68.17315, lon = 24.0921}
                            , label = Just "LUNCHBOX"
                            , pointType = Night
                            }
                        , plain 1 Place{lat = 68, lon = 24}
                        ]
                pointMenu utc ptm waypoints Nothing date 0
                    @?= Just
                        [ Just PointRow{index = 1, lines = ["W01 WP          N68 0.00 E024 0.00"], display = Plain}
                        , Just PointRow{index = 2, lines = ["W02 NS LUNCHBOX N68 10.39 E024 5.53"], display = Plain}
                        , Nothing
                        , Nothing
                        , Nothing
                        , Nothing
                        ]
                pointMenu utc (MapMode point) waypoints Nothing date 0 @?= Nothing
        , testCase
            ( "the expand key at a row expands it into the review's lines, boxed, one row at a time; again collapses "
                <> "it"
            )
            $ do
                let waypoints = numbered 3
                    one = togglePointInfo ptm 1
                    two = togglePointInfo one 2
                    rowsOf mode = pointMenu utc mode waypoints Nothing date 0
                take 1 <$> rowsOf one
                    @?= Just
                        [ Just
                            PointRow
                                { index = 1
                                , lines = reviewLines utc (plain 1 Place{lon = 24, lat = 68.01}) Nothing date
                                , display = Boxed
                                }
                        ]
                map (fmap (.display)) . take 2 <$> rowsOf two @?= Just [Just Plain, Just Boxed]
                togglePointInfo one 1 @?= ptm
        , testCase
            ( "a swipe scrolls a row at a time; the page arrows go to the next or previous page start, from wherever "
                <> "a swipe left it; neither goes past the last page's start"
            )
            $ do
                let points = 8
                    waypoints = numbered points
                    go mode action = fst (step mode action [] Nothing points)
                    first mode = map (fmap (.index)) . take 1 <$> pointMenu utc mode waypoints Nothing date 0
                    swiped = go ptm ScrollPointsForward
                    second = go swiped PagePointsForward
                pointMenuPage ptm points @?= Just MenuPage{page = 1, pages = 2}
                first swiped @?= Just [Just 2]
                pointMenuPage swiped points @?= Just MenuPage{page = 1, pages = 2}
                first second @?= Just [Just 7]
                pointMenuPage second points @?= Just MenuPage{page = 2, pages = 2}
                go second PagePointsForward @?= second
                go second ScrollPointsForward @?= second
                first (go swiped PagePointsBack) @?= Just [Just 1]
                go ptm PagePointsBack @?= ptm
                go ptm ScrollPointsBack @?= ptm
                pointMenuPage ptm 0 @?= Just MenuPage{page = 1, pages = 1}
                fst (press ptm ScrollPointsForward) @?= ptm
        , testCase "a tap on the map does nothing" $
            mapTap ptm @?= Nothing
        , testCase
            ( "a tap on a row returns to the POINT sub-page reviewing its point, the map no longer following the "
                <> "position"
            )
            $ do
                let following =
                        menuOver
                            initialMapPage{centering = Following, subPage = PointAdd Nothing TypeField}
                            6
                            (Just 7)
                acquirePoint following 7 @?= on (PointSubPage (Just 7) NoPointPrompt)
                acquirePoint (MapMode point) 7 @?= MapMode point
        , testProperty
            "holds its six rows and the peek at each end, the waypoints in index order from its scroll on"
            $ forAllShrink
                ((,,) <$> (nub <$> listOf (chooseInt (1, 20))) <*> chooseInt (0, 20) <*> chooseInt (0, 3))
                (\drawn -> [(nub is, s, p) | (is, s, p) <- shrink drawn, all (> 0) is, s >= 0, p >= 0])
            $ \(indexes, swipes, peek) ->
                let waypoints = [plain i Place{lon = 24, lat = 68} | i <- indexes]
                    swipe mode = fst (step mode ScrollPointsForward [] Nothing (length indexes))
                    scrolled = iterate swipe ptm !! swipes
                    rows = fromMaybe [] (pointMenu utc scrolled waypoints Nothing date peek)
                    from = maybe 0 (.at) (listScroll scrolled [] (length indexes))
                    listed = take (6 + peek + min peek from) (drop (from - peek) (sort indexes))
                in length rows === 6 + 2 * peek .&&. [row.index | Just row <- rows] === listed
        ]
  where
    point = initialMapPage{orientation = FreeOrientation, subPage = pointPage}
    menuOver page scroll expanded = PointMenuMode PointMenu{map = page, scroll, expanded}
    ptm = menuOver point 0 Nothing
    numbered :: Int -> [Waypoint]
    numbered count = [plain i Place{lon = 24, lat = 68 + fromIntegral i / 100} | i <- [1 .. count]]
