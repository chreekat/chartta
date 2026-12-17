module Chartta.Modes.ModeTest (tests) where

import Chartta.Modes.Mode
import Control.Monad (join)
import Data.List ((!?))
import Data.Set qualified as Set
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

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

tests :: TestTree
tests =
    testGroup
        "Modes.Mode"
        [ mapKeyTests
        , northUpTests
        , crosshairsTests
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
