module PointsTest (tests) where

import Data.Foldable (for_)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (choose, counterexample, forAll, testProperty)

import Chartta.Camera (Place (..), Point (..))
import Chartta.Clock (Clock (..), decimalYear)
import Chartta.Declination
import Chartta.Geo (bearingDegrees, latLonText, placeFromText)
import Chartta.Marks (pick)
import Chartta.Points
import Chartta.Review

here :: Place
here = Place{lat = 68, lon = 24.1}

point :: Waypoint
point = Waypoint{place = here, label = Nothing, kind = Plain}

lunch :: Waypoint
lunch = Waypoint{place = Place{lat = 68.17315, lon = 24.0921}, label = Just "LUNCH", kind = Break}

-- | Midnight as 2026 begins, in UTC.
newYear :: Clock
newYear = Clock{time = 1767225600, ahead = 0}

near :: Double -> Double -> Double -> Assertion
near most a b = assertBool (show a <> " is not " <> show b) (abs (a - b) < most)

tests :: TestTree
tests =
    testGroup
        "Points"
        [ testCase "a new point takes the lowest number that is free" $ do
            let next = nextIndex . Map.fromList . map (,point)
            map next [[], [1], [2], [1, 3], [1 .. 99]] @?= [1, 2, 1, 2, 100]
            map indexText [1, 100] @?= ["W01", "W100"]
        , testCase "the map has a point's label, or else its number" $ do
            mapText 1 point @?= "01"
            mapText 1 lunch @?= "LUNCH"
        , testCase "a label is uppercase, of at most 8 characters, and never blank" $
            map labeled ["lunch", "overnight", " kyl\228 ", "  "] @?= [Just "LUNCH", Just "OVERNIGH", Just "KYL\196", Nothing]
        , testCase "a review has its columns" $
            reviewLines newYear (Just Place{lat = 68.0921, lon = 24.0921}) (Just 809.6) 1 lunch
                @?= [ "W01 BR LUNCH    ETE 02:15 ETA 02:15"
                    , "                     347°M   9.0 KM"
                    , "N68 10.39 E024 5.53           810 M"
                    ]
        , testCase "a review leaves blank what isn't known" $ do
            let blank = Text.replicate 35 " "
            reviewLines newYear Nothing Nothing 1 lunch
                @?= [Text.justifyLeft 35 ' ' "W01 BR LUNCH", blank, Text.justifyLeft 35 ' ' "N68 10.39 E024 5.53"]
        , testCase "a review's time of arrival is local, and a short way's time has seconds" $ do
            let summer = Clock{time = newYear.time + 23.5 * 3600, ahead = 3 * 3600}
                first from = take 1 (reviewLines summer (Just from) Nothing 7 point)
            first here @?= ["W07 WP          ETE 0:00 ETA 02:30" `leftPadded` 16]
            first here{lat = 68.001} @?= ["W07 WP          ETE 1:40 ETA 02:31" `leftPadded` 16]
        , testCase "a bearing is the great circle's at its start" $
            for_ [(0, 1, 0), (1, 0, 90), (0, -1, 180), (-1, 0, 270)] $ \(lon, lat, bearing) ->
                near 1e-9 (bearingDegrees Place{lat = 0, lon = 0} Place{lat, lon}) bearing
        , testProperty "a place written is the one read, to the hundredth of a minute" $
            forAll (choose (-90, 90)) $ \lat -> forAll (choose (-180, 180)) $ \lon ->
                case placeFromText (latLonText Place{lat, lon}) of
                    Nothing -> counterexample "not read" False
                    Just read' -> counterexample (show read') (abs (read'.lat - lat) <= 0.0051 / 60 && abs (read'.lon - lon) <= 0.0051 / 60)
        , testCase "a place is read as the TSD's keyboard writes it, too, whatever the case and spaces" $
            for_
                ["N51 3.30 W002 24.82", "N51 03.30 W002 24.82", "N5103.30W00224.82", "n51 3.30 w002 24.82", "  N 51 3.30   W 002 24.82  "]
                (\text -> placeFromText text @?= placeFromText "N510330W0022482")
        , testCase "a text that is no whole place isn't read" $
            for_
                [ ""
                , "51 3.30 W002 24.82"
                , "N51 3.30 002 24.82"
                , "E002 24.82 N51 3.30"
                , "N51 3.30"
                , "N91 0.00 E000 0.00"
                , "N90 0.01 E000 0.00"
                , "N00 0.00 E181 0.00"
                , "N51 60.00 W002 24.82"
                , "N51 6000 W002 2482"
                , "N51 3.30 W002 24.82 X"
                , "N5 3.30 W2 24.82"
                , "N51 3 W002 24"
                , "N51 330 W002 2482"
                , "N51 3. W002 24.82"
                , "N5 1 3.30 W002 24.82"
                ]
                (\text -> (text, placeFromText text) @?= (text, Nothing))
        , testCase "a date is a decimal year" $ do
            decimalYear newYear @?= 2026
            near 1e-9 (decimalYear newYear{time = newYear.time + 182.5 * 86400}) 2026.5
        , testCase "a magnetic bearing is the true one less the declination" $
            near 1e-9 (magneticBearing newYear here here{lat = 69}) (360 - declination newYear here)
        , testCase "declination is as in WMM2025_TestValues.txt" $
            for_ published $ \(year, height, lat, lon, expected) ->
                near 0.01 (declinationAt year height Place{lat, lon}) expected
        , testCase "a finger picks the nearest point whose symbol or label, left of it, it touches" $ do
            let at x = Waypoint{place = Place{lat = 0, lon = x}, label = Just "ABC", kind = Plain}
                points = Map.fromList [(1, at 100), (2, at 160)]
                picked these x y = pick (\place -> Point{x = place.lon, y = 100}) these Point{x, y}
            picked points 104 96 @?= Just 1
            picked points 133 100 @?= Just 2
            picked points 70 100 @?= Just 1
            map (uncurry (picked (Map.singleton 1 (at 100)))) [(100, 125), (120, 100), (55, 100)] @?= [Nothing, Nothing, Nothing]
            picked (Map.singleton 1 (at 100){kind = NightStop}) 120 100 @?= Just 1
        ]

-- | With spaces after so many characters, for it to be as wide as a review.
leftPadded :: Text -> Int -> Text
leftPadded text at = let (before, after) = Text.splitAt at text in before <> Text.justifyRight (35 - at) ' ' after

-- | Decimal year, height in km, latitude, longitude, declination.
published :: [(Double, Double, Double, Double, Double)]
published =
    [ (2025, 28, 89, -121, -99.77)
    , (2025, 48, 80, -96, -29.91)
    , (2025, 54, 82, 87, 54.89)
    , (2025, 65, 43, 93, 0.50)
    , (2025, 51, -33, 109, -5.49)
    , (2025, 39, -59, -8, -15.75)
    , (2025, 3, -50, -103, 27.96)
    , (2025, 94, -29, -110, 15.74)
    , (2025, 66, 14, 143, -0.19)
    , (2025, 18, 0, 21, 1.29)
    , (2025.5, 6, -36, -137, 20.28)
    , (2025.5, 63, 26, 81, 0.51)
    , (2025.5, 69, 38, -144, 12.93)
    , (2025.5, 50, -70, -133, 57.21)
    , (2025.5, 8, -52, -75, 14.91)
    , (2025.5, 8, -66, 17, -33.14)
    , (2025.5, 22, -37, 140, 9.28)
    , (2025.5, 40, -12, -129, 10.76)
    , (2025.5, 44, 33, -118, 11.10)
    , (2025.5, 50, -81, -67, 28.13)
    , (2026, 74, -57, 3, -22.51)
    , (2026, 46, -24, -122, 14.01)
    , (2026, 69, 23, 63, 1.17)
    , (2026, 33, -3, -147, 9.71)
    , (2026, 47, -72, -22, -6.32)
    , (2026, 62, -14, 99, -1.43)
    , (2026, 83, 86, -46, -30.61)
    , (2026, 82, -64, 87, -81.74)
    , (2026, 34, -19, 43, -14.98)
    , (2026, 56, -81, 40, -59.77)
    , (2026.5, 14, 0, 80, -3.10)
    , (2026.5, 12, -82, -68, 29.79)
    , (2026.5, 44, -46, -42, -11.36)
    , (2026.5, 43, 17, 52, 1.19)
    , (2026.5, 64, 10, 78, -1.53)
    , (2026.5, 12, 33, -145, 11.96)
    , (2026.5, 12, -79, 115, -137.58)
    , (2026.5, 14, -33, -114, 18.12)
    , (2026.5, 19, 29, 66, 2.24)
    , (2026.5, 86, -11, 167, 10.24)
    , (2027, 37, -66, -5, -17.22)
    , (2027, 67, 72, -115, 13.73)
    , (2027, 44, 22, 174, 6.46)
    , (2027, 54, 54, 178, 0.63)
    , (2027, 57, -43, 50, -48.27)
    , (2027, 44, -43, -111, 24.31)
    , (2027, 12, -63, 178, 57.87)
    , (2027, 38, 27, -169, 8.48)
    , (2027, 61, 59, -77, -16.48)
    , (2027, 67, -47, -32, -13.52)
    , (2027.5, 8, 62, 53, 19.39)
    , (2027.5, 77, -68, -7, -16.19)
    , (2027.5, 98, -5, 159, 7.79)
    , (2027.5, 34, -29, -107, 15.64)
    , (2027.5, 60, 27, 65, 1.85)
    , (2027.5, 73, -72, 95, -102.64)
    , (2027.5, 96, -46, -85, 17.93)
    , (2027.5, 0, -13, -59, -17.49)
    , (2027.5, 16, 66, -178, 0.37)
    , (2027.5, 72, -87, 38, -65.44)
    , (2028, 49, 20, 167, 5.10)
    , (2028, 71, 5, -13, -6.47)
    , (2028, 95, 14, 65, -0.51)
    , (2028, 86, -85, -79, 41.09)
    , (2028, 30, -36, -64, -4.65)
    , (2028, 75, 79, 125, -18.59)
    , (2028, 21, 6, -32, -14.34)
    , (2028, 1, -76, -75, 29.87)
    , (2028, 45, -46, -41, -11.68)
    , (2028, 11, -22, -21, -23.24)
    , (2028.5, 28, 54, -120, 15.43)
    , (2028.5, 68, -58, 156, 41.57)
    , (2028.5, 39, -65, -88, 29.45)
    , (2028.5, 27, -23, 81, -13.27)
    , (2028.5, 11, 34, 0, 1.57)
    , (2028.5, 72, -62, 65, -67.87)
    , (2028.5, 55, 86, 70, 67.64)
    , (2028.5, 59, 32, 163, 0.15)
    , (2028.5, 65, 48, 148, -9.55)
    , (2028.5, 95, 30, 28, 4.56)
    , (2029, 95, -60, -59, 8.58)
    , (2029, 95, -70, 42, -55.06)
    , (2029, 50, 87, -154, -73.48)
    , (2029, 58, 32, 19, 4.11)
    , (2029, 57, 34, -13, -1.89)
    , (2029, 38, -76, 49, -64.28)
    , (2029, 49, -50, -179, 32.11)
    , (2029, 90, -55, -171, 38.65)
    , (2029, 41, 42, -19, -4.13)
    , (2029, 19, 46, -22, -5.65)
    , (2029.5, 31, 13, -132, 9.04)
    , (2029.5, 93, -2, 158, 7.09)
    , (2029.5, 51, -76, 40, -56.34)
    , (2029.5, 64, 22, -132, 10.23)
    , (2029.5, 26, -65, 55, -63.48)
    , (2029.5, 66, -21, 32, -14.63)
    , (2029.5, 18, 9, -172, 9.24)
    , (2029.5, 63, 88, 26, 36.52)
    , (2029.5, 33, 17, 5, 0.89)
    , (2029.5, 77, -18, 138, 4.45)
    ]
