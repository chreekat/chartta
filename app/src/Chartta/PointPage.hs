-- | The POINT sub-page: reviewing, adding, changing and deleting the points on
-- the map, one format at a time.
module Chartta.PointPage
    ( PointPage (..)
    , Format (..)
    , Asking (..)
    , Adding (..)
    , Draft (..)
    , Question (..)
    , pointPage
    , PointAction (..)
    , pressPoint
    , reviewed
    , highlighted
    , shown
    , review
    , keepReviewing
    , Tap (..)
    , tapFor
    , placed
    , boxed
    , Prompt (..)
    , TextPrompt (..)
    , Keys (..)
    , promptOf
    , entered
    , pointPrompt
    , indexNamed
    )
where

import Data.Char (isDigit)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Text.Read (readMaybe)

import Chartta.Camera (Place)
import Chartta.Geo (latLonText, placeFromText)
import Chartta.Points (PointType (..), Points, Waypoint (..), indexText, labelLimit, labeled, nextIndex)

data PointPage = PointPage
    { reviewing :: Maybe Int
      -- ^ The number of the point under review, or that comes back under it
      -- after a format that has none.
    , format :: Format
    }
    deriving (Eq, Show)

data Format
    = Reviewing Asking
    | Adding Adding
    | -- | With what of the point is asked for, if anything: not its place.
      Editing (Maybe Question)
    | Deleting Asking
    | -- | With the points that a drag boxed.
      DeletingMany (Set Int)
    deriving (Eq, Show)

-- | Whether POINT>'s prompt for a point is open.
data Asking = Quiet | AskingPoint
    deriving (Eq, Show, Enum, Bounded)

data Adding
    = -- | A tap on the map is to say where.
      Placing
    | Describing Draft Question
    deriving (Eq, Show)

-- | A point that isn't one yet.
data Draft = Draft
    { at :: Maybe Place
      -- ^ Where the user tapped, unless all of it is keyed in.
    , kind :: PointType
    , label :: Maybe Text
    }
    deriving (Eq, Show)

-- | What a prompt asks for, in this order.
data Question = AskType | AskLabel | AskPlace
    deriving (Eq, Show, Enum, Bounded)

-- | As POINT opens it.
pointPage :: PointPage
pointPage = PointPage{reviewing = Nothing, format = Reviewing Quiet}

data PointAction
    = -- | POINT>.
      ToggleAsking
    | ToggleAdd
    | -- | TYPE> of ADD: a point is keyed in, not tapped.
      ToggleKeying
    | ToggleEdit
    | -- | TYPE> of EDIT.
      ToggleType
    | -- | In a prompt for one.
      Choose PointType
    | AskToDelete
    | ToggleMany
    | -- | YES.
      DeletePoints
    | -- | NO.
      KeepPoints
    deriving (Eq, Ord, Show)

-- | The points and the page after a key press or a choice.
pressPoint :: PointAction -> (Points, PointPage) -> (Points, PointPage)
pressPoint action (points, page) = case (action, page.format) of
    (ToggleAsking, Reviewing asking) -> to (Reviewing (other asking))
    (ToggleAsking, Deleting asking) -> to (Deleting (other asking))
    (ToggleAdd, Adding _) -> to (Reviewing Quiet)
    (ToggleAdd, _) -> to (Adding Placing)
    (ToggleKeying, Adding Placing) ->
        to (Adding (Describing Draft{at = Nothing, kind = Plain, label = Nothing} AskType))
    (ToggleKeying, Adding _) -> to (Adding Placing)
    (ToggleEdit, Editing _) -> to (Reviewing Quiet)
    (ToggleEdit, _) -> to (Editing Nothing)
    (ToggleType, Editing Nothing) | Just _ <- page.reviewing -> to (Editing (Just AskType))
    (ToggleType, Editing _) -> to (Editing Nothing)
    (Choose kind, Adding (Describing draft AskType)) ->
        to (Adding (Describing Draft{at = draft.at, kind, label = draft.label} AskLabel))
    (Choose kind, Editing (Just AskType)) ->
        ( changed (\point -> Waypoint{place = point.place, label = point.label, kind})
        , page{format = Editing (Just AskLabel)}
        )
    (AskToDelete, _) -> to (Deleting Quiet)
    (ToggleMany, Deleting _) -> to (DeletingMany Set.empty)
    (ToggleMany, DeletingMany _) -> to (Deleting Quiet)
    -- Not while a number is being typed: that point isn't the one under review
    -- yet.
    (DeletePoints, Deleting Quiet) | Just index <- page.reviewing -> (Map.delete index points, pointPage)
    (DeletePoints, DeletingMany many) | not (Set.null many) -> (points `Map.withoutKeys` many, pointPage)
    (KeepPoints, _) -> to (Reviewing Quiet)
    _ -> (points, page)
    where
        to format = (points, page{format})
        other = \case Quiet -> AskingPoint; AskingPoint -> Quiet
        changed how = maybe id (Map.adjust how) page.reviewing points

-- | The number of the point under review.
reviewed :: PointPage -> Maybe Int
reviewed page = case page.format of
    Adding _ -> Nothing
    DeletingMany _ -> Nothing
    _ -> page.reviewing

-- | The points whose labels are.
highlighted :: PointPage -> Set Int
highlighted page = case page.format of
    DeletingMany many -> many
    _ -> foldMap Set.singleton (reviewed page)

-- | The points that the map shows: one that is still being described is there
-- too.
shown :: PointPage -> Points -> Points
shown page points = case page.format of
    Adding (Describing Draft{at = Just place, kind, label} _) ->
        Map.insert (nextIndex points) Waypoint{place, label, kind} points
    _ -> points

review :: Int -> PointPage -> PointPage
review index page = page{reviewing = Just index}

-- | There is always one of the points to review while there are any: this one or
-- else the first, if none was chosen.
keepReviewing :: Maybe Int -> Points -> PointPage -> PointPage
keepReviewing first points page
    | maybe True (`Map.notMember` points) page.reviewing =
        page{reviewing = maybe (fst <$> Map.lookupMin points) Just first}
    | otherwise = page

-- | What a tap on the map is for.
data Tap
    = -- | The point that it touches.
      ReviewPoint
    | -- | 'placed' there.
      PlacePoint
    deriving (Eq, Show)

tapFor :: PointPage -> Maybe Tap
tapFor page = case page.format of
    Reviewing _ -> Just ReviewPoint
    Deleting _ -> Just ReviewPoint
    Editing Nothing -> Just ReviewPoint
    Editing _ -> Nothing
    Adding Placing -> Just PlacePoint
    Adding (Describing _ AskPlace) -> Just PlacePoint
    Adding _ -> Nothing
    DeletingMany _ -> Nothing

-- | A new point is at this place: it is described next, unless it was before.
placed :: Place -> (Points, PointPage) -> (Points, PointPage)
placed place (points, page) = case page.format of
    Adding Placing ->
        (points, page{format = Adding (Describing Draft{at = Just place, kind = Plain, label = Nothing} AskType)})
    Adding (Describing draft AskPlace) -> made draft place points
    _ -> (points, page)

-- | A new point, under review.
made :: Draft -> Place -> Points -> (Points, PointPage)
made draft place points =
    (Map.insert index Waypoint{place, label = draft.label, kind = draft.kind} points, pointPage{reviewing = Just index})
    where
        index = nextIndex points

-- | A drag has a box around these points and no others. Nothing if drags aren't
-- for that.
boxed :: PointPage -> Maybe (Set Int -> PointPage)
boxed page = case page.format of
    DeletingMany _ -> Just (\many -> page{format = DeletingMany many})
    _ -> Nothing

data Prompt
    = -- | For one of the types.
      TypePrompt Text
    | AnyText TextPrompt
    deriving (Eq, Show)

data TextPrompt = TextPrompt
    { prompt :: Text
    , limit :: Int
      -- ^ The most characters it takes.
    , initial :: Text
      -- ^ What is there to be changed.
    , keys :: Keys
    }
    deriving (Eq, Show)

data Keys = Letters | Digits
    deriving (Eq, Show, Enum, Bounded)

-- | What the page asks for, given where the phone is.
promptOf :: Maybe Place -> Points -> PointPage -> Maybe Prompt
promptOf here points page = case page.format of
    Reviewing AskingPoint -> Just pointPrompt
    Deleting AskingPoint -> Just pointPrompt
    Editing (Just question) -> do
        index <- page.reviewing
        waypoint <- Map.lookup index points
        pure (asking index question waypoint.label)
    Adding (Describing draft question) -> Just (asking (nextIndex points) question draft.label)
    _ -> Nothing
    where
        asking index question label = case question of
            AskType -> TypePrompt (indexText index <> " TYPE:")
            AskLabel ->
                AnyText
                    TextPrompt
                        { prompt = indexText index <> " LABEL:"
                        , limit = labelLimit
                        , initial = maybe "" id label
                        , keys = Letters
                        }
            AskPlace ->
                AnyText
                    TextPrompt
                        { prompt = indexText index <> " LAT/LONG:"
                          -- As 'latLonText' at its longest.
                        , limit = 21
                        , initial = maybe "" latLonText here
                        , keys = Letters
                        }

-- | For the number of a point. The W that every one has is there; the rest are
-- digits.
pointPrompt :: Prompt
pointPrompt = AnyText TextPrompt{prompt = "POINT:", limit = 4, initial = "W", keys = Digits}

-- | The points and the page after a text is entered in the prompt, or nothing
-- if the prompt can't take it. No such point just closes POINT>'s.
entered :: Text -> (Points, PointPage) -> Maybe (Points, PointPage)
entered text (points, page) = case page.format of
    Reviewing AskingPoint -> Just (points, named page{format = Reviewing Quiet})
    Deleting AskingPoint -> Just (points, named page{format = Deleting Quiet})
    Editing (Just AskLabel) ->
        Just
            ( maybe
                id
                (Map.adjust (\point -> Waypoint{place = point.place, label = labeled text, kind = point.kind}))
                page.reviewing
                points
            , page{format = Editing Nothing}
            )
    Adding (Describing draft AskLabel) ->
        let draft' = Draft{at = draft.at, kind = draft.kind, label = labeled text}
         in Just $ case draft.at of
                Just place -> made draft' place points
                Nothing -> (points, page{format = Adding (Describing draft' AskPlace)})
    Adding (Describing draft AskPlace) -> do
        place <- case placeFromText text of
            Nothing -> (.place) <$> (indexNamed points text >>= (`Map.lookup` points))
            read' -> read'
        Just (made draft place points)
    _ -> Nothing
    where
        named = maybe id review (indexNamed points text)

-- | The number of the point that a text names, with or without its W.
indexNamed :: Points -> Text -> Maybe Int
indexNamed points text
    | not (Text.null digits)
    , Text.all isDigit digits
    , Just index <- readMaybe (Text.unpack digits)
    , index `Map.member` points =
        Just index
    | otherwise = Nothing
    where
        name = Text.toUpper (Text.strip text)
        digits = maybe name id (Text.stripPrefix "W" name)
