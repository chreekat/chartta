module DocumentsTest (tests) where

import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Property, choose, elements, forAll, testProperty, (===))

import Chartta.Camera (Place (..))
import Chartta.Documents
import Chartta.Points

number :: Double -> Value
number = toJSON

documents :: [(Int, [(Text, Value)])] -> Map Int Document
documents = Map.fromList . map (fmap Map.fromList)

tests :: TestTree
tests =
    testGroup
        "Documents"
        [ testProperty "a point saved is the one read" pointReadBack
        , testCase "a type or label not understood is named, and the point is plain or unnamed" $
            pointFrom (object ["lat" .= number 68, "lon" .= number 24.1, "type" .= String "shelter", "label" .= object ["fi" .= String "LAAVU"], "later" .= True])
                @?= Just (Waypoint{place = Place{lat = 68, lon = 24.1}, label = Nothing, kind = Plain}, Set.fromList ["type", "label"])
        , testCase "a document without a place that can be read holds no point" $
            map
                (pointFrom . object)
                [ ["lat" .= String "north", "lon" .= number 24]
                , ["lon" .= number 24]
                , ["lat" .= Null, "lon" .= number 24]
                , ["lat" .= number 91, "lon" .= number 24]
                ]
                @?= replicate 4 Nothing
        , testCase "a save patches what changed, a member gone as null, and deletes documents gone" $
            editsOf
                Map.empty
                (documents [(1, [("lat", number 68), ("label", String "A")]), (2, [("lat", number 69)]), (4, [("lat", number 1)])])
                (documents [(1, [("lat", number 68)]), (3, [("lat", number 70)]), (4, [("lat", number 1)])])
                @?= Edits{patches = documents [(1, [("label", Null)]), (3, [("lat", number 70)])], deleted = Set.singleton 2}
        , testCase "a save leaves a member not understood alone, unless the document is new" $
            editsOf
                (Map.fromList [(1, Set.singleton "type"), (2, Set.singleton "type")])
                (documents [(1, [("type", String "waypoint"), ("label", String "A")])])
                (documents [(1, [("type", String "parking"), ("label", String "B")]), (2, [("type", String "parking")])])
                @?= Edits{patches = documents [(1, [("label", String "B")]), (2, [("type", String "parking")])], deleted = Set.empty}
        ]

pointReadBack :: Property
pointReadBack =
    forAll (Place <$> choose (-90, 90) <*> choose (-180, 180)) $ \place ->
        forAll (elements [Nothing, Just "LUNCH"]) $ \label ->
            forAll (elements [minBound ..]) $ \kind ->
                let waypoint = Waypoint{place, label, kind}
                 in pointFrom (toJSON (pointDocument waypoint)) === Just (waypoint, Set.empty)
