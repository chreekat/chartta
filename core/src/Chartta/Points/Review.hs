-- | The review window's text for a waypoint.
module Chartta.Points.Review
    ( reviewLines
    , routeReviewLines
    , clockText
    ) where

import Chartta.Geo (Place, headingText, latLonText, pathKm)
import Chartta.Geo.Declination (magneticBearing)
import Chartta.Numeric (fixed, padLeft)
import Chartta.Points.Waypoint (Waypoint (..), indexText, typeCode)
import Chartta.Routes.Closing (eteText)
import Chartta.Routes.Plan (plannedEte)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (LocalTime (..), TimeOfDay (..), TimeZone, UTCTime, addUTCTime, utcToLocalTime)

-- | The review window's width, in characters.
width :: Int
width = 35

-- | The review window's three lines for a waypoint, laid out in the TSD's columns, with its magnetic bearing,
-- its distance and the planned ETE and ETA, if the phone's position is known. Columns for data not kept yet stay
-- blank.
reviewLines
    :: TimeZone
    -- ^ The zone whose clock the ETA is read on.
    -> Waypoint
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> UTCTime
    -- ^ Now.
    -> [Text]
reviewLines zone waypoint here date =
    [ headline waypoint measures
    , -- Datum and MGRS; magnetic bearing; distance.
      Text.replicate (width - 14) " " <> padLeft 5 ' ' measures.bearing <> padLeft 9 ' ' measures.distance
    , -- Latitude and longitude; altitude and distance in NM.
      padRight width (latLonText waypoint.position)
    ]
  where
    measures = measuresTo zone waypoint here date []

-- | The ROUTE sub-page's cut-down review window for a waypoint, as the TSD's on its RTE sub-page: the first line
-- of 'reviewLines', then only the distance.
routeReviewLines
    :: TimeZone
    -- ^ The zone whose clock the ETA is read on.
    -> Waypoint
    -> Maybe Place
    -- ^ Where the phone is, if known.
    -> UTCTime
    -- ^ Now.
    -> [Place]
    -- ^ The places the way from the phone to the waypoint goes through.
    -> [Text]
routeReviewLines zone waypoint here date via =
    [ headline waypoint measures
    , -- Distance.
      padLeft width ' ' measures.distance
    , -- Distance in NM.
      Text.replicate width " "
    ]
  where
    measures = measuresTo zone waypoint here date via

-- | What a review measures from the phone to a waypoint; all blank without the phone's position.
data Measures = Measures
    { bearing :: Text
    -- ^ The magnetic bearing, straight.
    , distance :: Text
    , times :: Text
    -- ^ The planned ETE and ETA.
    }

measuresTo :: TimeZone -> Waypoint -> Maybe Place -> UTCTime -> [Place] -> Measures
measuresTo zone waypoint here date via = case here of
    Nothing -> Measures{bearing = "", distance = "", times = ""}
    Just from ->
        let km = pathKm ([from] <> via <> [waypoint.position])
            ete = plannedEte km
        in Measures
            { bearing = headingText (magneticBearing from waypoint.position date) <> "°M"
            , distance = fixed 1 km <> " KM"
            , times = "ETE " <> eteText ete <> " ETA " <> clockText zone (addUTCTime ete date)
            }

-- | A review's first line: index, the type's code as the TSD's identification, label; ETE and ETA.
headline :: Waypoint -> Measures -> Text
headline waypoint measures =
    padRight 16 (Text.unwords [indexText waypoint, typeCode waypoint.pointType, fromMaybe "" waypoint.label])
        <> padLeft (width - 16) ' ' measures.times

padRight :: Int -> Text -> Text
padRight n = Text.justifyLeft n ' '

-- | A time's clock time in a zone, HH:MM.
clockText :: TimeZone -> UTCTime -> Text
clockText zone time =
    two clock.todHour <> ":" <> two clock.todMin
  where
    clock = (utcToLocalTime zone time).localTimeOfDay
    two = padLeft 2 '0' . Text.pack . show
