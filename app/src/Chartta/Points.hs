-- | The points that the user put on the map.
module Chartta.Points
    ( Points
    , Waypoint (..)
    , PointType (..)
    , typeName
    , typeCode
    , indexText
    , mapText
    , nextIndex
    , labelLimit
    , labeled
    )
where

import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text

import Chartta.Camera (Place)

-- | By their numbers, from 1.
type Points = Map Int Waypoint

data Waypoint = Waypoint
    { place :: Place
    , label :: Maybe Text
      -- ^ As 'labeled' gives it.
    , kind :: PointType
    }
    deriving (Eq, Show)

-- | The TSD's identifier, but spelled out, and a flat set. In the order that
-- the display lists them.
data PointType
    = Start
    | -- | A lunch, a break, a short stop.
      Break
    | End
    | -- | Where a night is spent.
      NightStop
    | -- | Where the car is left.
      Parking
    | Plain
    deriving (Eq, Ord, Show, Enum, Bounded)

-- | As the display writes it.
typeName :: PointType -> Text
typeName = \case
    Start -> "START"
    Break -> "BREAK"
    End -> "END"
    NightStop -> "NIGHT STOP"
    Parking -> "PARKING"
    Plain -> "WAYPOINT"

-- | Two letters, as the TSD's identification.
typeCode :: PointType -> Text
typeCode = \case
    Start -> "ST"
    Break -> "BR"
    End -> "EN"
    NightStop -> "NS"
    Parking -> "PK"
    Plain -> "WP"

-- | A point's number as the display writes it.
indexText :: Int -> Text
indexText index = "W" <> digits index

-- | What the map labels a point with: its label, or else its number.
mapText :: Int -> Waypoint -> Text
mapText index waypoint = maybe (digits index) id waypoint.label

-- | Two at least, as on the TSD.
digits :: Int -> Text
digits index = Text.justifyRight 2 '0' (Text.pack (show index))

-- | The lowest number that no point has.
nextIndex :: Points -> Int
nextIndex points = head' (filter (`Map.notMember` points) [1 ..])
    where
        head' = foldr const 1

-- | The most characters that a label has.
labelLimit :: Int
labelLimit = 8

-- | The label that a text makes, if any.
labeled :: Text -> Maybe Text
labeled text
    | Text.null label = Nothing
    | otherwise = Just label
    where
        label = Text.take labelLimit (Text.toUpper (Text.strip text))
