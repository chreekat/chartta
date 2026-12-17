module Chartta.AdvisoriesTest (tests) where

import Chartta.Advisories
import Chartta.Tracking (FixCheck (..), LocationTrouble (..), Tracking (..), initialTracking)
import Data.Set (Set)
import Data.Set qualified as Set
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Gen, forAllShrink, sublistOf, testProperty, (===))

genAdvisories :: Gen (Set Advisory)
genAdvisories = Set.fromList <$> sublistOf [minBound ..]

-- | Each set with one advisory fewer.
shrinkAdvisories :: Set Advisory -> [Set Advisory]
shrinkAdvisories advisories = [Set.delete advisory advisories | advisory <- Set.toList advisories]

tests :: TestTree
tests =
    testGroup
        "Advisories"
        [ testCase "location off or refused says so" $ do
            activeAdvisories initialTracking{trouble = Just Off} @?= Set.fromList [LocationOff]
            activeAdvisories initialTracking{trouble = Just Refused, check = Failed} @?= Set.fromList [LocationRefused]
        , testCase "no fix only once a check for one has failed" $ do
            activeAdvisories initialTracking @?= Set.empty
            activeAdvisories initialTracking{check = Checking} @?= Set.empty
            activeAdvisories initialTracking{check = Failed} @?= Set.fromList [NoFix]
        , testCase
            "cleared advisories stay cleared while in force, and come back once they have cleared up and return"
            $ do
                let both = Set.fromList [LocationOff, NoFix]
                shownAdvisories both (Set.fromList [NoFix]) @?= [LocationOff]
                stillCleared (Set.fromList [NoFix, LocationOff]) (Set.fromList [NoFix]) @?= Set.fromList [NoFix]
        , testCase "advisories read as the EUFD writes them" $
            map advisoryText [minBound ..] @?= ["LOCATION OFF", "LOCATION REFUSED", "NO GPS FIX"]
        , testProperty "the advisories shown are those in force and not cleared, each once, in the fixed order" $
            forAllShrink genAdvisories shrinkAdvisories $ \active ->
                forAllShrink genAdvisories shrinkAdvisories $ \cleared ->
                    shownAdvisories active cleared
                        === [a | a <- [minBound ..], a `Set.member` active, a `Set.notMember` cleared]
        ]
