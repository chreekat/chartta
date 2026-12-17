module Chartta.TrackingTest (tests) where

import Chartta.Geo (Place (..))
import Chartta.Tracking
import Data.Time (NominalDiffTime, UTCTime (..), addUTCTime, fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Gen, chooseInt, elements, forAllShrink, oneof, shrinkBoundedEnum, testProperty, (===))

now :: UTCTime
now = UTCTime (fromGregorian 2026 12 3) (12 * 3600)

ago :: NominalDiffTime -> UTCTime
ago seconds = addUTCTime (negate seconds) now

here :: Place
here = Place{lat = 68, lon = 24}

fix :: Fix
fix = Fix{place = here, accuracyM = 12, at = now}

-- | A tracking in any standing, with a fix and a beginning some seconds before 'now', or without.
genTracking :: Gen Tracking
genTracking = do
    lastFix <- oneof [pure Nothing, Just . ago . fromIntegral <$> chooseInt (0, 100)]
    since <- oneof [pure Nothing, Just . ago . fromIntegral <$> chooseInt (0, 100)]
    trouble <- elements (Nothing : map Just [minBound ..])
    check <- elements [minBound ..]
    pure initialTracking{here = here <$ lastFix, lastFix, since, trouble, check}

-- | Toward 'initialTracking', a field at a time.
shrinkTracking :: Tracking -> [Tracking]
shrinkTracking tracking =
    [tracking{here = Nothing, lastFix = Nothing} | Just _ <- [tracking.lastFix]]
        <> [tracking{since = Nothing} | Just _ <- [tracking.since]]
        <> [tracking{trouble = Nothing} | Just _ <- [tracking.trouble]]
        <> [tracking{check} | check <- shrinkBoundedEnum tracking.check]

genEvent :: Gen LocationEvent
genEvent = elements (TrackingStarted : FixEvent fix : map Unavailable [minBound ..])

-- | Toward 'TrackingStarted'.
shrinkEvent :: LocationEvent -> [LocationEvent]
shrinkEvent event = [TrackingStarted | event /= TrackingStarted]

tests :: TestTree
tests =
    testGroup
        "Tracking"
        [ testGroup
            "events"
            [ testCase "a fix is the position, now, and ends trouble and any check" $ do
                let troubled = initialTracking{trouble = Just Off, check = Failed}
                track troubled (FixEvent fix) now
                    @?= initialTracking{here = Just here, accuracyM = Just 12, lastFix = Just now}
            , testCase "tracking starting again ends trouble and any check, and keeps the last fix" $ do
                let lastOne = initialTracking{here = Just here, lastFix = Just (ago 60), trouble = Just Off}
                track lastOne TrackingStarted now
                    @?= initialTracking{here = Just here, lastFix = Just (ago 60), since = Just now}
            , testCase "trouble keeps the last fix and ends any check" $ do
                let lastOne = initialTracking{here = Just here, lastFix = Just (ago 5), check = Checking}
                track lastOne (Unavailable Refused) now
                    @?= initialTracking{here = Just here, lastFix = Just (ago 5), trouble = Just Refused}
            , testProperty "any event ends a check and keeps when tracking began, unless it begins anew" $
                forAllShrink genTracking shrinkTracking $ \tracking ->
                    forAllShrink genEvent shrinkEvent $ \event ->
                        let after = track tracking event now
                         in (after.check, after.since)
                                === (Idle, if event == TrackingStarted then Just now else tracking.since)
            ]
        , testGroup
            "checking for a fix"
            [ testCase
                "is due once none has come for 10 s since the last fix or since tracking started, whichever was later"
                $ do
                    checkDue initialTracking{lastFix = Just (ago 5), since = Just (ago 100)} now @?= False
                    checkDue initialTracking{lastFix = Just (ago 15), since = Just (ago 100)} now @?= True
                    checkDue initialTracking{since = Just (ago 15)} now @?= True
                    checkDue initialTracking{since = Just (ago 5)} now @?= False
                    checkDue initialTracking{lastFix = Just (ago 600), since = Just (ago 5)} now @?= False
            , testCase "is not due while one is under way or failed, nor in trouble" $ do
                checkDue initialTracking{lastFix = Just (ago 45), check = Checking} now @?= False
                checkDue initialTracking{lastFix = Just (ago 45), check = Failed} now @?= False
                checkDue initialTracking{lastFix = Just (ago 45), trouble = Just Off} now @?= False
            , testCase
                ( "its fix is taken; without one the fix is lost; "
                    <> "a result for a check no longer under way changes nothing"
                )
                $ do
                    let asking = checking initialTracking{lastFix = Just (ago 15)}
                    asking.check @?= Checking
                    checked asking (Just fix) now
                        @?= initialTracking{here = Just here, accuracyM = Just 12, lastFix = Just now}
                    (checked asking Nothing now).check @?= Failed
                    let moved = track asking (FixEvent fix) now
                    checked moved Nothing now @?= moved
            ]
        , testCase "the position is stale once a check failed, or in trouble" $ do
            freshness initialTracking @?= Live
            freshness initialTracking{check = Checking} @?= Live
            freshness initialTracking{check = Failed} @?= Stale
            freshness initialTracking{trouble = Just Off} @?= Stale
        ]
