module TrackingTest (tests) where

import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (Positive (..), testProperty)

import CameraTest (AnyCamera (..))
import Chartta.Advisories
import Chartta.Archive (Kind (..))
import Chartta.Camera (Camera (..), Place (..))
import Chartta.Geo
import Chartta.Tracking

here :: Place
here = Place{lat = 68.17315, lon = 24.0921}

fixAt :: Double -> Fix
fixAt at = Fix{place = here, accuracy = Just 12, at}

-- | A fix at 100 s, following since the start.
fixed :: Tracking
fixed = track (Fixed (fixAt 100)) (track (Following 0) untracked)

tests :: TestTree
tests =
    testGroup
        "Tracking"
        [ testCase "a fix, or following anew, ends trouble; trouble keeps the last fix" $ do
            let troubled = track (Unavailable Off) fixed
            (troubled.fix, troubled.trouble) @?= (Just (fixAt 100), Just Off)
            track (Fixed (fixAt 200)) troubled @?= fixed{fix = Just (fixAt 200)}
            track (Following 150) troubled @?= fixed{since = Just 150}
        , testCase "a fix is lost once none has come for long, since the last or since following began" $ do
            map (`lost` fixed) [101, 170, 171] @?= [False, False, True]
            map (`lost` track (Following 160) fixed) [171, 230, 231] @?= [False, False, True]
            lost 1000 untracked @?= False
            lost 1000 (track (Unavailable Off) fixed) @?= False
        , testCase "the position is stale once its fix is old, or in trouble, and following anew doesn't change that" $ do
            freshness 101 fixed @?= Live
            freshness 171 fixed @?= Stale
            freshness 101 (track (Unavailable Refused) fixed) @?= Stale
            freshness 10_000 (track (Following 10_000) fixed) @?= Stale
        , testCase "location trouble shows, or that there is no fix, and then the credits" $ do
            let said now tracking = advisoryText <$> Set.toList (advisories False now tracking Nothing (Set.fromList [Raster, Vector]))
                credits = ["MAP © OPENSTREETMAP", "MAP © MAANMITTAUSLAITOS"]
            said 101 fixed @?= credits
            said 171 fixed @?= "NO GPS FIX" : credits
            said 171 (track (Unavailable Off) fixed) @?= "LOCATION OFF" : credits
            said 171 (track (Unavailable Refused) fixed) @?= "LOCATION REFUSED" : credits
        , testCase "the window has the place, and how close or how old it is" $ do
            positionLines 0 untracked @?= Nothing
            positionLines 101 fixed @?= Just [Text.replicate 27 " " <> "±12M", "N68 10.39 E024 5.53            "]
            let first now fix = maybe "" Text.strip (firstOf (positionLines now fixed{fix = Just fix, since = Nothing}))
                old = fixAt 0
            first 1 old{accuracy = Just 1234} @?= "±1.2KM"
            first 1 old{accuracy = Nothing} @?= ""
            map (`first` old) [75, 240, 7300] @?= ["LAST 1 MIN", "LAST 4 MIN", "LAST 2 H"]
            maybe "" Text.strip (firstOf (positionLines 45 (track (Unavailable Off) fixed{fix = Just old}))) @?= "LAST 45 S"
        , testCase "a place is written by hemisphere, and rounds up to a whole degree" $ do
            latLonText Place{lat = -33.8688, lon = 151.2093} @?= "S33 52.13 E151 12.56"
            latLonText Place{lat = 0.99999, lon = -0.001} @?= "N01 0.00 W000 0.06"
        , testCase "a degree of latitude is 111.2 km" $
            assertBool "" (abs (distanceKm Place{lat = 60, lon = 25} Place{lat = 61, lon = 25} - 111.195) < 0.01)
        , testProperty "a circle is closed, and as wide as it says" $ \(AnyCamera camera) (Positive meters) ->
            let km = min 1 (meters / 1000)
                ring = circleAround camera.center km
             in take 1 ring == drop 48 ring && all (\at -> abs (distanceKm camera.center at - km) < km / 100 + 1e-6) ring
        , testCase "every trouble has its words" $
            assertBool "" (all (isJust . Text.stripPrefix "LOCATION " . advisoryText . Position) [minBound ..])
        ]
    where
        firstOf :: Maybe [Text] -> Maybe Text
        firstOf = fmap (Text.concat . take 1)
