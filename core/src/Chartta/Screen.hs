-- | What a shell draws, as data.
module Chartta.Screen
    ( view
    , peek
    , maastokarttaStyle
    , mapLayer
    ) where

import Chartta.Advisories (activeAdvisories, advisoryText, shownAdvisories)
import Chartta.App (Event (..), Model, Scale, closingKmh, offLimits, timeToDestination)
import Chartta.App qualified as App
import Chartta.Geo (circleAround, headingText)
import Chartta.Map.RouteMarks (Chevron, alpha, legChevrons, routeIntensity)
import Chartta.Map.RouteMarks qualified as RouteMarks
import Chartta.Modes.Mode
    ( Action (..)
    , Bezel (..)
    , Centering (..)
    , Grid (..)
    , KeyDisplay (..)
    , ListScroll
    , MapDrag (..)
    , MapOrientation (..)
    , MenuPage
    , Mode (..)
    , OpenMenu (..)
    , Opens (..)
    , PointRow
    , PresentPosition (..)
    , RouteColumn
    , RouteRow
    , RouteSelect (..)
    , RouteStanding (..)
    , SoftKeySpec
    , Status (..)
    , SubPage (..)
    , Underline (..)
    , WaypointStatus
    )
import Chartta.Modes.Mode qualified as Mode
import Chartta.Numeric (fixed, roundHalfAway)
import Chartta.Points.Waypoint (PointType (..), Waypoint, mapText, waypointNumbered)
import Chartta.Points.Waypoint qualified as Waypoint
import Chartta.Routes.Closing (eteText)
import Chartta.Routes.Navigation (commandHeading)
import Chartta.Routes.Navigation qualified as Navigation
import Chartta.Routes.Route (currentName, currentRoute)
import Chartta.Store.Settings qualified as Settings
import Chartta.Tracking (Freshness (..), freshness)
import Chartta.Tracking qualified as Tracking
import Chartta.Ui.Grid (gridSquare, gridStatus)
import Chartta.Ui.Hue (chromeInk)
import Chartta.Ui.Hue qualified as Hue
import Chartta.Wire (eventValue, placeValue)
import Data.Aeson (Value (..), object, (.=))
import Data.Maybe (mapMaybe)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (TimeZone, UTCTime)

-- | How many entries past each end of a list the route window, the route menu and the point menu hold, for a
-- swipe to bring in.
peek :: Int
peek = 1

-- | The id of the map's raster layer.
mapLayer :: Text
mapLayer = "maastokartta"

-- | A MapLibre style that draws one raster archive, the @maastokartta@ as the pipeline packed it, from a local
-- file and nothing else.
maastokarttaStyle
    :: Text
    -- ^ The archive's path.
    -> Value
maastokarttaStyle archivePath =
    object
        [ "version" .= (8 :: Int)
        , "sources"
            .= object
                [ "maastokartta"
                    .= object
                        [ "type" .= text "raster"
                        , "url" .= ("pmtiles://file://" <> archivePath)
                        , "tileSize" .= (256 :: Int)
                        , "attribution" .= text "© Maanmittauslaitos"
                        ]
                ]
        , "layers"
            .= [ object ["id" .= mapLayer, "type" .= text "raster", "source" .= text "maastokartta"]
               ]
        ]

-- | The screen a model shows: every key, window and mark, each thing that can be pressed carrying the event a
-- press sends.
view
    :: TimeZone
    -- ^ The zone whose clock times are read on.
    -> UTCTime
    -- ^ Now.
    -> Model
    -> Value
view zone now model =
    object
        [ "ink" .= [ink.red, ink.green, ink.blue]
        , "page" .= page
        , "keys"
            .= object
                [ "top" .= row "top" keys.top
                , "left" .= map (fmap (keyValue "aligned")) keys.left
                , "right" .= map (fmap (keyValue "aligned")) keys.right
                , "bottom" .= row "bottom" keys.bottom
                ]
        , "grid" .= (mapPage.grid == GridShown)
        , "gridStatus" .= (if mapPage.grid == GridShown then gridText <$> model.scale else Nothing)
        , "bezel" .= (mapPage.bezel == BezelShown)
        , "dragMenu" .= dragMenu
        , "confirm" .= confirm
        , "routeWindow" .= routeWindowValue
        , "routeMenu" .= routeMenuValue
        , "pointMenu" .= pointMenuValue
        , "commandHeading" .= heading
        , "waypointStatus" .= fmap waypointStatusValue (Mode.waypointStatus mode model.navigation route waypoints here)
        , "presentPosition" .= presentPosition
        , "status" .= fmap statusValue (Mode.status zone mode waypoints here now route model.navigation)
        , "advisories" .= map advisoryText (shownAdvisories (activeAdvisories model.tracking) model.cleared)
        , "clearAdvisories" .= eventValue ClearAdvisories
        , "map" .= mapValue
        ]
  where
    mode = model.mode
    mapPage = Mode.mapOf mode
    waypoints = model.waypoints
    route = currentRoute model.routes
    here = model.tracking.here
    fresh = freshness model.tracking
    ink = chromeInk model.hue
    keys = Mode.softKeys mode waypoints (offLimits model)
    scroll = Mode.listScroll mode route (length waypoints)

    page = text $ case mode of
        MapMode _ -> "map"
        RouteMenuMode _ -> "routeMenu"
        PointMenuMode _ -> "pointMenu"

    row :: Text -> [Maybe SoftKeySpec] -> [Maybe Value]
    row edge = zipWith (\slot -> fmap (keyValue (anchor edge slot))) [0 :: Int ..]

    anchor :: Text -> Int -> Text
    anchor edge slot = case (mode, edge, slot) of
        (MapMode _, "bottom", 1) -> "endsAtCenter"
        (PointMenuMode _, "bottom", 1) -> "endsAtCenter"
        (_, "bottom", 2) -> "startsAtCenter"
        (_, "bottom", 3) -> "startsAtCenter"
        _ -> "aligned"

    gridText :: Scale -> Text
    gridText scale = gridStatus (gridSquare scale.width scale.height * scale.metersPerPixel / 1000)

    dragMenu = case mode of
        MapMode m -> case m.menu of
            NoMenu -> Nothing
            ZoomMenu -> Just (dragMenuValue "zoom" "right" "ZOOM" "OUT" "" "IN")
            BrightnessMenu ->
                Just (dragMenuValue "brightness" "left" "BRIGHT" "HI" (whole (model.brightness * 100) <> "%") "LO")
            HueMenu -> Just (dragMenuValue "hue" "left" "HUE" "" (whole model.hue <> "°") "")
        _ -> Nothing

    confirm = case mode of
        RouteMenuMode menu -> Just $ case menu.deleting of
            Nothing ->
                confirmValue
                    "RTE"
                    3
                    [ ("NEW", menu.select == NewRoute, Key SelectNewRoute)
                    , ("DELETE", menu.select == DeleteRoute, Key SelectDeleteRoute)
                    ]
            Just _ -> confirmValue "DEL" 3 [("YES", False, ConfirmRouteDelete), ("NO", False, Key AbortRouteDelete)]
        MapMode m | PointDelete _ _ <- m.subPage ->
            Just (confirmValue "DEL" 2 [("YES", False, ConfirmDelete), ("NO", False, Key AbortDelete)])
        _ -> Nothing

    routeWindowValue = do
        window <- Mode.routeWindow mode route model.navigation (currentName model.routes) peek
        at <- scroll
        pure $
            object
                [ "title" .= window.title
                , "rows" .= map (fmap routeRowValue) window.rows
                , "scroll" .= scrollValue at (Key ScrollRouteForward) (Key ScrollRouteBack)
                ]

    routeMenuValue = do
        columns <- Mode.routeMenu mode model.routes waypoints peek
        at <- scroll
        pure $
            object
                [ "columns" .= map (fmap routeColumnValue) columns
                , "scroll" .= scrollValue at (Key ScrollRoutesForward) (Key ScrollRoutesBack)
                , "page" .= fmap menuPageValue (Mode.routeMenuPage mode)
                , "preview" .= fmap (map (placeValue . (.position))) (Mode.routePreview mode model.routes waypoints)
                ]

    pointMenuValue = do
        rows <- Mode.pointMenu zone mode waypoints here now peek
        at <- scroll
        pure $
            object
                [ "rows" .= map (fmap pointRowValue) rows
                , "scroll" .= scrollValue at (Key ScrollPointsForward) (Key ScrollPointsBack)
                , "page" .= fmap menuPageValue (Mode.pointMenuPage mode (length waypoints))
                ]

    heading = case mode of
        MapMode _ -> headingText <$> commandHeading model.navigation route waypoints here now
        _ -> Nothing

    waypointStatusValue :: WaypointStatus -> Value
    waypointStatusValue window =
        object
            [ "index" .= Text.justifyLeft 3 ' ' window.indexText
            , "distance" .= Text.justifyRight 7 ' ' distance
            , "unit" .= unit
            , "closing" .= Text.justifyRight 3 ' ' (maybe "0" whole (closingKmh model))
            , "ete" .= fmap eteText (timeToDestination model)
            ]
      where
        (distance, unit) = case window.distance of
            Just km | km < 0.2 -> (whole (km * 1000), text " M ")
            Just km -> (fixed 1 km, " KM")
            Nothing -> ("", "   ")

    presentPosition = do
        lines' <-
            Mode.presentPositionLines mode here model.tracking.accuracyM fresh model.tracking.lastFix now
        pure (object ["lines" .= lines', "stale" .= (fresh == Stale)])

    mapValue =
        object
            [ "style" .= maastokarttaStyle model.archive
            , "layer" .= mapLayer
            , "brightness" .= model.brightness
            , "northUp" .= (mapPage.orientation == NorthUp)
            , "following" .= (mapPage.centering == Following)
            , "camera" .= fmap cameraValue startingCamera
            , "here" .= fmap placeValue here
            , "hereStale" .= (fresh == Stale)
            , "accuracy" .= accuracy
            , "waypoints" .= map waypointValue waypoints
            , "route" .= map placeValue routePlaces
            , "routeAlpha" .= alpha intensity
            , "chevrons" .= map chevronValue (legChevrons routePlaces)
            , "direct" .= fmap (placeValue . (.position)) (waypointNumbered waypoints =<< model.navigation.direct)
            , "tap" .= (Mode.mapTap mode /= Nothing)
            , "dragSelects" .= (Mode.mapDrag mode == Select)
            ]
      where
        startingCamera = case model.stored.camera of
            Settings.Known camera -> Just camera
            _ -> Nothing
        routePlaces = map (.position) (mapMaybe (waypointNumbered waypoints) route)
        intensity = routeIntensity model.navigation.direct
        -- Only beside the present position window, and only for a current fix.
        accuracy = case (Mode.presentPositionIn mode, fresh, here, model.tracking.accuracyM) of
            (PresentPositionShown, Live, Just at, Just meters) -> Just (map placeValue (circleAround at (meters / 1000) 48))
            _ -> Nothing
        marked = Mode.highlighted mode
        waypointValue :: Waypoint -> Value
        waypointValue waypoint =
            object
                [ "index" .= waypoint.index
                , "text" .= mapText waypoint
                , "type" .= typeName waypoint.pointType
                , "place" .= placeValue waypoint.position
                , "highlighted" .= Set.member waypoint.index marked
                ]

text :: Text -> Text
text = id

-- | A number as whole digits.
whole :: Double -> Text
whole = Text.pack . show . roundHalfAway

keyValue
    :: Text
    -- ^ Where the label sits against its button's line.
    -> SoftKeySpec
    -> Value
keyValue anchor key =
    object
        [ "label" .= key.label
        , "opensSubPage" .= (key.opens == OpensSubPage)
        , "display" .= displayName key.display
        , "anchor" .= anchor
        , "event" .= eventValue (Key key.action)
        ]

displayName :: KeyDisplay -> Text
displayName display = case display of
    Plain -> "plain"
    Boxed -> "boxed"
    Inverse -> "inverse"
    Partial -> "partial"
    Disabled -> "disabled"

typeName :: PointType -> Text
typeName pointType = case pointType of
    PlainWaypoint -> "waypoint"
    Parking -> "parking"
    Start -> "start"
    Rest -> "rest"
    Night -> "night"
    End -> "end"

dragMenuValue :: Text -> Text -> Text -> Text -> Text -> Text -> Value
dragMenuValue kind edge title top middle bottom =
    object
        [ "kind" .= kind
        , "edge" .= edge
        , "title" .= title
        , "top" .= top
        , "middle" .= middle
        , "bottom" .= bottom
        , "close" .= eventValue (Key CloseMenu)
        ]

confirmValue
    :: Text
    -- ^ The title.
    -> Int
    -- ^ The left column's slot the first item takes, from 0 at the top.
    -> [(Text, Bool, Event)]
    -- ^ Each item's label, whether it is boxed, and what a press sends.
    -> Value
confirmValue title first items =
    object
        [ "title" .= title
        , "first" .= first
        , "items"
            .= [ object
                    [ "label" .= label
                    , "display" .= displayName (if boxed then Boxed else Plain)
                    , "event" .= eventValue event
                    ]
               | (label, boxed, event) <- items
               ]
        ]

scrollValue :: ListScroll -> Event -> Event -> Value
scrollValue scroll forward back =
    object ["at" .= scroll.at, "last" .= scroll.last, "forward" .= eventValue forward, "back" .= eventValue back]

menuPageValue :: MenuPage -> Value
menuPageValue indicator = object ["page" .= indicator.page, "pages" .= indicator.pages]

routeRowValue :: RouteRow -> Value
routeRowValue slot =
    object
        [ "label" .= slot.label
        , "display" .= displayName slot.display
        , "underlined" .= (slot.underline == Underlined)
        , "event" .= eventValue (RouteSlot slot.position)
        ]

routeColumnValue :: RouteColumn -> Value
routeColumnValue column =
    object
        [ "name" .= column.name
        , "display" .= displayName column.display
        , "current" .= (column.current == CurrentRoute)
        , "stats" .= column.stats
        , "event" .= eventValue (RouteMenuPress column.index)
        ]

pointRowValue :: PointRow -> Value
pointRowValue entry =
    object
        [ "lines" .= entry.lines
        , "display" .= displayName entry.display
        , "event" .= eventValue (PointRow entry.index)
        , "expand" .= eventValue (PointInfo entry.index)
        ]

statusValue :: Status -> Value
statusValue status = case status of
    StatusLine line -> object ["kind" .= text "line", "text" .= line]
    PointReview review -> object ["kind" .= text "review", "text" .= review]
    ChoicePrompt prompt choices ->
        object
            [ "kind" .= text "choice"
            , "text" .= prompt
            , "choices" .= [eventValue (Choose choice) | (choice, _) <- zip [0 ..] choices]
            , "labels" .= choices
            ]
    TextPrompt prompt limit initial ->
        object ["kind" .= text "text", "text" .= prompt, "limit" .= limit, "initial" .= initial]

cameraValue :: Settings.Camera -> Value
cameraValue camera = object ["center" .= placeValue camera.center, "zoom" .= camera.zoom, "bearing" .= camera.bearing]

chevronValue :: Chevron -> Value
chevronValue chevron = object ["at" .= placeValue chevron.at, "heading" .= chevron.heading]
