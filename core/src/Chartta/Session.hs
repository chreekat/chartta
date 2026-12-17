-- | The app running over its store: opened from what was saved, and saving as it changes.
module Chartta.Session
    ( Session (..)
    , Saved (..)
    , open
    , advance
    ) where

import Chartta.App (Effect, Event, Model (..), update)
import Chartta.Map.Brightness (initialBrightness)
import Chartta.Modes.Mode (Mode (..), mapOf)
import Chartta.Points.Waypoint qualified as Waypoint
import Chartta.Routes.Closing (initialClosing)
import Chartta.Routes.Navigation (initialNavigation)
import Chartta.Routes.Route qualified as Route
import Chartta.Store.Nav (routeDocs, routesFrom, waypointDoc, waypointFrom)
import Chartta.Store.Nav qualified as Nav
import Chartta.Store.Settings (Stored (..), settingsChanged, settingsDoc, settingsFrom, startingMap, valueOr)
import Chartta.Store.Settings qualified as Settings
import Chartta.Store.Store (DocTable (..), docsChanged, openStore, readDocs, readSettings, writeDocs, writeSettings)
import Chartta.Store.Store qualified as Store
import Chartta.Tracking (initialTracking)
import Chartta.Ui.Hue (initialHue)
import Control.Monad (unless)
import Data.Aeson (Object)
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Time (UTCTime)
import Database.SQLite3 (Database)

-- | The app and the store it saves to.
data Session = Session
    { database :: Database
    , model :: Model
    , saved :: Saved
    -- ^ What the store holds of the model.
    }

-- | The documents the store holds of a model.
data Saved = Saved
    { settings :: Object
    , waypoints :: Map Int Object
    -- ^ By waypoint number.
    , routes :: Map Text Object
    -- ^ By route name.
    }
    deriving stock (Eq, Show)

-- | The documents that hold a model.
savedOf :: Model -> Saved
savedOf model =
    Saved
        { settings =
            settingsDoc model.hue model.brightness (mapOf model.mode) model.camera model.routes.current model.navigation
        , waypoints = Map.fromList [(waypoint.index, waypointDoc waypoint) | waypoint <- model.waypoints]
        , routes = routeDocs model.routes
        }

-- | Opens the store at a path, making it if there is none, and the app as the store left it, on the main page.
open
    :: FilePath
    -- ^ The store's path.
    -> Text
    -- ^ The map archive's path.
    -> IO Session
open path archive = do
    database <- openStore path
    stored <- settingsFrom <$> readSettings database
    waypointDocs <- readDocs database WaypointTable
    routeDocuments <- readDocs database RouteTable
    let readWaypoints = mapMaybe (uncurry waypointFrom) (Map.toList waypointDocs)
        model =
            Model
                { mode = MapMode (startingMap stored)
                , waypoints = sortOn (.index) (map (.waypoint) readWaypoints)
                , routes = routesFrom routeDocuments (valueOr stored.currentRoute 0)
                , navigation = valueOr stored.navigation initialNavigation
                , closing = initialClosing
                , tracking = initialTracking
                , cleared = Set.empty
                , brightness = valueOr stored.brightness initialBrightness
                , hue = valueOr stored.hue initialHue
                , camera = case stored.camera of
                    Known camera -> Just camera
                    _ -> Nothing
                , scale = Nothing
                , stored
                , notUnderstood =
                    Map.fromList
                        [ (entry.waypoint.index, entry.notUnderstood)
                        | entry <- readWaypoints
                        , not (Set.null entry.notUnderstood)
                        ]
                , archive
                }
    pure Session{database, model, saved = savedOf model}

-- | Takes an event: the app moves on, what changed of it is saved, and the effects are the shell's to perform.
advance
    :: UTCTime
    -- ^ Now.
    -> Event
    -> Session
    -> IO (Session, [Effect])
advance now event session = do
    let (model, effects) = update now event session.model
        saved = savedOf model
        waypointChange = docsChanged session.saved.waypoints saved.waypoints model.notUnderstood
        routeChange = docsChanged session.saved.routes saved.routes Map.empty
    unless (saved == session.saved) $ do
        writeSettings session.database (settingsChanged model.stored session.saved.settings saved.settings)
        writeDocs session.database WaypointTable waypointChange.patches waypointChange.deleted
        writeDocs session.database RouteTable routeChange.patches Set.empty
    pure
        ( session
            { model = model{notUnderstood = Map.withoutKeys model.notUnderstood waypointChange.deleted}
            , saved
            }
        , effects
        )
