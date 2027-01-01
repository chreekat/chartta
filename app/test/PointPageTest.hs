module PointPageTest (tests, formats) where

import Data.Map.Strict qualified as Map
import Data.Maybe (isNothing)
import Data.Set qualified as Set
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertFailure, testCase, (@?=))
import Test.Tasty.QuickCheck (Gen, conjoin, elements, forAll, listOf, oneof, testProperty, (===))

import Chartta.Camera (Place (..))
import Chartta.Geo (latLonText)
import Chartta.PointPage
import Chartta.Points

here, there :: Place
here = Place{lat = 68, lon = 24.1}
there = Place{lat = 69, lon = 25}

at' :: Place -> Waypoint
at' place = Waypoint{place, label = Nothing, kind = Plain}

numbered :: [Int] -> Points
numbered = Map.fromList . map (\index -> (index, (at' here){place = here{lat = 60 + fromIntegral index}}))

-- | One of each, and each way that it can be.
formats :: [Format]
formats =
    (Reviewing <$> [minBound ..])
        <> ( Adding
                <$> ( Placing
                        : [Describing Draft{at, kind = NightStop, label = Nothing} question | (at, question) <- asked]
                    )
           )
        <> (Editing <$> [Nothing, Just AskType, Just AskLabel])
        <> (Deleting <$> [minBound ..])
        <> [DeletingMany Set.empty]
    where
        asked =
            [(Just here, AskType), (Just here, AskLabel), (Nothing, AskType), (Nothing, AskLabel), (Nothing, AskPlace)]

page :: Maybe Int -> Format -> PointPage
page reviewing format = PointPage{reviewing, format}

-- | What a prompt says, and the text there is to change.
says :: Points -> PointPage -> Maybe (Text, Maybe Text)
says points it =
    promptOf (Just here) points it >>= \case
        TypePrompt text -> Just (text, Nothing)
        AnyText asked -> Just (asked.prompt, Just asked.initial)

typed :: Text -> (Points, PointPage) -> IO (Points, PointPage)
typed text = maybe (assertFailure ("can't take " <> show text)) pure . entered text

tests :: TestTree
tests =
    testGroup
        "PointPage"
        [ testCase "a tap in ADD is asked for its type and then its label, and is a point only then" $ do
            let placing = (numbered [1, 3], page (Just 3) (Adding Placing))
                typing = placed there placing
                labeling = pressPoint (Choose Break) typing
            tapFor (snd placing) @?= Just PlacePoint
            fst typing @?= numbered [1, 3]
            tapFor (snd typing) @?= Nothing
            uncurry says typing @?= Just ("W02 TYPE:", Nothing)
            uncurry says labeling @?= Just ("W02 LABEL:", Just "")
            fst labeling @?= numbered [1, 3]
            Map.lookup 2 (shown (snd labeling) (fst labeling)) @?= Just Waypoint{place = there, label = Nothing, kind = Break}
            (points, done) <- typed "lunch" labeling
            done @?= page (Just 2) (Reviewing Quiet)
            points @?= Map.insert 2 Waypoint{place = there, label = Just "LUNCH", kind = Break} (numbered [1, 3])
        , testCase "leaving ADD before that makes no point, and the review comes back" $ do
            let placing = (numbered [1, 3], page (Just 3) (Adding Placing))
            for' [placing, placed there placing, pressPoint ToggleKeying placing] $ \adding -> do
                reviewed (snd adding) @?= Nothing
                pressPoint ToggleAdd adding @?= (numbered [1, 3], page (Just 3) (Reviewing Quiet))
        , testCase "a point can be keyed in: its type, its label, then its place, the phone's to begin with" $ do
            let typing = pressPoint ToggleKeying (numbered [1], page (Just 1) (Adding Placing))
            uncurry says typing @?= Just ("W02 TYPE:", Nothing)
            pressPoint ToggleKeying typing @?= (numbered [1], page (Just 1) (Adding Placing))
            placing <- typed "car" (pressPoint (Choose Parking) typing)
            uncurry says placing @?= Just ("W02 LAT/LONG:", Just (latLonText here))
            let made place = (Map.insert 2 Waypoint{place, label = Just "CAR", kind = Parking} (numbered [1]), page (Just 2) (Reviewing Quiet))
            entered "N690000E0250000" placing @?= Just (made there)
            -- Or another point's place, or where the map is tapped.
            entered "w1" placing @?= Just (made here{lat = 61})
            tapFor (snd placing) @?= Just PlacePoint
            placed there placing @?= made there
            entered "N99" placing @?= Nothing
        , testCase "TYPE> of EDIT asks for the type and then the label of the point under review" $ do
            let editing = pressPoint ToggleEdit (numbered [1, 2], page (Just 2) (Reviewing Quiet))
                typing = pressPoint ToggleType editing
                labeling = pressPoint (Choose End) typing
            editing @?= (numbered [1, 2], page (Just 2) (Editing Nothing))
            uncurry says typing @?= Just ("W02 TYPE:", Nothing)
            tapFor (snd typing) @?= Nothing
            uncurry says labeling @?= Just ("W02 LABEL:", Just "")
            (points, done) <- typed "dinner" labeling
            done @?= snd editing
            points @?= Map.adjust (\it -> Waypoint{place = it.place, label = Just "DINNER", kind = End}) 2 (numbered [1, 2])
            uncurry says (pressPoint (Choose End) (pressPoint ToggleType (points, done))) @?= Just ("W02 LABEL:", Just "DINNER")
            pressPoint ToggleType typing @?= editing
            pressPoint ToggleEdit editing @?= (numbered [1, 2], page (Just 2) (Reviewing Quiet))
            let none = (Map.empty, page Nothing (Editing Nothing))
            pressPoint ToggleType none @?= none
        , testCase "POINT> takes a point's number, with or without its W; anything else just closes it" $
            for' [Reviewing, Deleting] $ \format -> do
                let asking = pressPoint ToggleAsking (numbered [1, 3], page (Just 1) (format Quiet))
                uncurry says asking @?= Just ("POINT:", Just "W")
                pressPoint ToggleAsking asking @?= (numbered [1, 3], page (Just 1) (format Quiet))
                for' ["W03", "w3", " 3 ", "03"] $ \text ->
                    entered text asking @?= Just (numbered [1, 3], page (Just 3) (format Quiet))
                for' ["W02", "X1", "", "W", "lunch", "99999999999999999999"] $ \text ->
                    entered text asking @?= Just (numbered [1, 3], page (Just 1) (format Quiet))
        , testCase "DEL's YES deletes the point under review, and its NO doesn't" $ do
            let deleting = pressPoint AskToDelete (numbered [1, 2], page (Just 2) (Reviewing Quiet))
                none = (Map.empty, page Nothing (Deleting Quiet))
            pressPoint DeletePoints deleting @?= (numbered [1], pointPage)
            pressPoint KeepPoints deleting @?= (numbered [1, 2], page (Just 2) (Reviewing Quiet))
            pressPoint DeletePoints none @?= none
        , testCase "DEL's YES does nothing while a point's number is being typed" $ do
            let asking = pressPoint ToggleAsking (numbered [1, 2], page (Just 1) (Deleting Quiet))
            pressPoint DeletePoints asking @?= asking
            (_, chosen) <- typed "W02" asking
            pressPoint DeletePoints (numbered [1, 2], chosen) @?= (numbered [1], pointPage)
        , testCase "MULTIPLE's YES deletes those that the last drag boxed, if any" $ do
            let many = pressPoint ToggleMany (numbered [1, 2, 3], page (Just 2) (Deleting Quiet))
                select these = fmap ($ Set.fromList these) (boxed (snd many))
            tapFor (snd many) @?= Nothing
            reviewed (snd many) @?= Nothing
            pressPoint DeletePoints many @?= many
            (highlighted <$> select [1, 3]) @?= Just (Set.fromList [1, 3])
            (pressPoint DeletePoints . (numbered [1, 2, 3],) <$> select [1, 3]) @?= Just (numbered [2], pointPage)
            pressPoint ToggleMany many @?= (numbered [1, 2, 3], page (Just 2) (Deleting Quiet))
            isNothing (boxed (page (Just 2) (Deleting Quiet))) @?= True
        , testCase "one of the points is always there to review while there are any" $ do
            let kept first index = (keepReviewing first (numbered [2, 5]) (page index (Deleting Quiet))).reviewing
            map (kept Nothing) [Nothing, Just 5, Just 3] @?= [Just 2, Just 5, Just 2]
            map (kept (Just 5)) [Nothing, Just 2] @?= [Just 5, Just 2]
            (keepReviewing Nothing Map.empty (page (Just 3) (Reviewing Quiet))).reviewing @?= Nothing
        , testProperty "whatever is pressed, only YES deletes, and only an entry or a tap adds" $
            forAll (elements formats) $ \format -> forAll (listOf action) $ \actions ->
                let points = numbered [1, 2, 4]
                    (after, _) = foldl (flip pressPoint) (points, page (Just 2) format) (filter (/= DeletePoints) actions)
                 in conjoin [Map.keysSet after === Map.keysSet points, fmap (.place) after === fmap (.place) points]
        ]
    where
        for' :: [a] -> (a -> Assertion) -> Assertion
        for' = flip mapM_

action :: Gen PointAction
action =
    oneof
        [ elements [ToggleAsking, ToggleAdd, ToggleKeying, ToggleEdit, ToggleType, AskToDelete, ToggleMany, DeletePoints, KeepPoints]
        , Choose <$> elements [minBound ..]
        ]
