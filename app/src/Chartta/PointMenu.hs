-- | PT MENU's list of all points, six at a time, one at each side key's line.
module Chartta.PointMenu
    ( Listing (..)
    , Row (..)
    , listing
    , rowsShown
    , lastStart
    , nextPage
    , pageBefore
    )
where

import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text

import Chartta.Geo (latLonText)
import Chartta.Points (Points, Waypoint (..), indexText, labelLimit, typeCode)

-- | What of the list there is to see.
data Listing = Listing
    { page, pages :: Int
      -- ^ From 1; that of the first row.
    , rows :: [Row]
    }
    deriving (Eq, Show)

data Row = Row
    { order :: Int
      -- ^ How many are before it in the list.
    , index :: Int
    , lines :: [Text]
    , expanded :: Bool
      -- ^ It has what a review has.
    }
    deriving (Eq, Show)

rowsShown :: Int
rowsShown = 6

-- | Of the points, scrolled by so many rows, given the point whose row is
-- expanded, if any, and what a review says of one.
listing :: (Int -> Waypoint -> [Text]) -> Maybe Int -> Double -> Points -> Listing
listing review expanded scrolled points =
    Listing
        { page = round scrolled `div` rowsShown + 1
        , pages = lastStart (Map.size points) `div` rowsShown + 1
        , rows =
            [ if Just index == expanded
                then Row{order, index, lines = review index waypoint, expanded = True}
                else Row{order, index, lines = [rowText index waypoint], expanded = False}
            | (order, (index, waypoint)) <-
                -- One that is expanded reaches past its row.
                take (rowsShown + 3) (drop (first - 1) (zip [0 ..] (Map.toList points)))
            ]
        }
    where
        first = floor scrolled

-- | A point in the list's columns: its number, type, label and place.
rowText :: Int -> Waypoint -> Text
rowText index waypoint =
    Text.unwords
        [ Text.justifyLeft 3 ' ' (indexText index)
        , typeCode waypoint.kind
        , Text.justifyLeft labelLimit ' ' (maybe "" id waypoint.label)
        , latLonText waypoint.place
        ]

-- | The first row of the last page, for so many points.
lastStart :: Int -> Int
lastStart points = max 0 ((points - 1) `div` rowsShown * rowsShown)

-- | Of a list that shows so many rows at a time and ends once this one is the
-- first: the first row of the page after the one that a row is on.
nextPage :: Int -> Int -> Int -> Int
nextPage each end row = min end ((row `div` each + 1) * each)

-- | The first row of this row's page, or if that is this row, of the page
-- before.
pageBefore :: Int -> Int -> Int
pageBefore each row = max 0 ((row - 1) `div` each * each)
