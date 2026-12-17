-- | The points the user puts on the map.
module Chartta.Points.Waypoint
    ( PointType (..)
    , typeText
    , typeCode
    , Waypoint (..)
    , indexText
    , mapText
    , indexTextOf
    , nextIndex
    , indexLimit
    , indexNamed
    , nextIndexText
    , addWaypoint
    , deleteWaypoint
    , labelLimit
    , nameWaypoint
    , waypointNumbered
    , retypeWaypoint
    ) where

import Chartta.Geo (Place)
import Chartta.Numeric (padLeft)
import Data.Char (isAscii, isDigit)
import Data.List (find)
import Data.Maybe (fromMaybe)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text

-- | What kind of point a waypoint is: the TSD's identifier, but spelled out, and a flat set.
data PointType
    = PlainWaypoint
    | -- | Where the car is left.
      Parking
    | Start
    | -- | A lunch, a break, a short stop.
      Rest
    | -- | Where a night is spent.
      Night
    | End
    deriving stock (Eq, Ord, Show, Enum, Bounded)

-- | A type's name as the display writes it.
typeText :: PointType -> Text
typeText = \case
    PlainWaypoint -> "WAYPOINT"
    Parking -> "PARKING"
    Start -> "START"
    Rest -> "BREAK"
    Night -> "NIGHT STOP"
    End -> "END"

-- | A type's two-letter code, as the TSD's identification.
typeCode :: PointType -> Text
typeCode = \case
    PlainWaypoint -> "WP"
    Parking -> "PK"
    Start -> "ST"
    Rest -> "BR"
    Night -> "NS"
    End -> "EN"

-- | A point the user put on the map.
data Waypoint = Waypoint
    { index :: Int
    -- ^ Its number among the waypoints, from 1; no two share one.
    , position :: Place
    , label :: Maybe Text
    -- ^ What the user called it: uppercase, at most 'labelLimit' characters, never blank. 'Nothing' when unnamed.
    , pointType :: PointType
    }
    deriving stock (Eq, Show)

-- | A waypoint's index as the display writes it: @W@ and its number, at least two digits, as the TSD's point
-- index.
indexText :: Waypoint -> Text
indexText waypoint = indexTextOf waypoint.index

-- | What the map labels a waypoint with: its label, or else its number, at least two digits, as the TSD labels a
-- point.
mapText :: Waypoint -> Text
mapText waypoint = fromMaybe (twoDigits waypoint.index) waypoint.label

twoDigits :: Int -> Text
twoDigits = padLeft 2 '0' . Text.pack . show

-- | The index of the waypoint of a number as the display writes it.
indexTextOf :: Int -> Text
indexTextOf index = "W" <> twoDigits index

-- | The lowest index no waypoint holds.
nextIndex :: [Waypoint] -> Int
nextIndex waypoints =
    fromMaybe 1 (find (`Set.notMember` taken) [1 ..])
  where
    taken = Set.fromList (map (.index) waypoints)

-- | The most characters an index typed in holds.
indexLimit :: Int
indexLimit = 4

-- | The index of the waypoint that a text names: its index, in any case, or just its number; 'Nothing' when it
-- names none.
indexNamed :: [Waypoint] -> Text -> Maybe Int
indexNamed waypoints text
    | Text.null digits || not (Text.all isAsciiDigit digits) = Nothing
    | otherwise = (.index) <$> find ((== number) . toInteger . (.index)) waypoints
  where
    typed = Text.toUpper (Text.strip text)
    digits = fromMaybe typed (Text.stripPrefix "W" typed)
    isAsciiDigit c = isAscii c && isDigit c
    number = Text.foldl' (\n c -> n * 10 + toInteger (fromEnum c - fromEnum '0')) 0 digits

-- | The index the next waypoint added gets, as the display writes it.
nextIndexText :: [Waypoint] -> Text
nextIndexText = indexTextOf . nextIndex

-- | The waypoints with a new, plain, unnamed one at a place.
addWaypoint :: [Waypoint] -> Place -> [Waypoint]
addWaypoint waypoints position =
    waypoints <> [Waypoint{index = nextIndex waypoints, position, label = Nothing, pointType = PlainWaypoint}]

-- | The waypoints without the one of an index.
deleteWaypoint :: [Waypoint] -> Int -> [Waypoint]
deleteWaypoint waypoints index = filter ((/= index) . (.index)) waypoints

-- | The most characters a waypoint's label holds.
labelLimit :: Int
labelLimit = 8

-- | The waypoints with the one of an index called a text, made uppercase and cut to 'labelLimit'; blank text
-- leaves it unnamed.
nameWaypoint :: [Waypoint] -> Int -> Text -> [Waypoint]
nameWaypoint waypoints index text =
    [if w.index == index then w{label} else w | w <- waypoints]
  where
    trimmed = Text.toUpper (Text.strip text)
    label = if Text.null trimmed then Nothing else Just (Text.take labelLimit trimmed)

-- | The waypoint of an index, if any.
waypointNumbered :: [Waypoint] -> Int -> Maybe Waypoint
waypointNumbered waypoints index = find ((== index) . (.index)) waypoints

-- | The waypoints with the one of an index of a type.
retypeWaypoint :: [Waypoint] -> Int -> PointType -> [Waypoint]
retypeWaypoint waypoints index pointType = [if w.index == index then w{pointType} else w | w <- waypoints]
