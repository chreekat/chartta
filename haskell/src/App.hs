-- | chartta on the phone: turns what Android says into the core's events, and
-- shows and saves what comes of them, all on Android's main thread.
module App (handler) where

import Application (Event (..), Handler, application, onMain)
import Control.Concurrent (ThreadId, forkIO, killThread, threadDelay)
import Control.Concurrent.MVar (MVar, newEmptyMVar, putMVar, takeMVar)
import Control.Exception (finally)
import Control.Monad (forever, unless, when)
import Data.Foldable (for_, traverse_)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Text qualified as Text
import GHC.Clock (getMonotonicTime)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Camera (Camera)
import Chartta.Mode (MapPage (..), Visibility, mapOf)
import Chartta.Settings (settingsFrom)
import Chartta.Sheets (Held (..), Sheet, sheetsUnder)
import Chartta.Shell (Screen, drawing)
import Chartta.State (State (..), moving, screen, started, step)
import Chartta.State qualified as State
import Chartta.Store (Store, closeStore, openStore, readSettings, writeSettings)
import Chartta.Style (contourLayers, style)
import Phone.Map (Chart (..))
import Phone.Map qualified as Chart
import Phone.Overlay (Overlay (..))
import Phone.Overlay qualified as Overlay

data App = App
    { store :: Store
    , sheets :: Map Sheet Held
    , state :: IORef State
    , window :: IORef (Maybe Window)
    }

data Clock = Clock{thread :: ThreadId, ended :: MVar ()}

-- | What an activity shows.
data Window = Window
    { activity :: Object
    , chart :: Chart
    , overlay :: Overlay
    , ready :: Maybe Object
      -- ^ The MapLibreMap.
    , styled :: Maybe Object
      -- ^ Its Style.
    , shows :: Shows
    }

-- | What of the state a window has been told, once it has been.
data Shows = Shows
    { drawn :: Maybe Screen
    , camera :: Maybe Camera
    , brightness :: Maybe Double
    , contours :: Maybe Visibility
    , awaiting :: Bool
      -- ^ The overlay is to tell of the next frame.
    }

handler :: Handler
handler = application opened (\env (app, _) -> happened env app) closed

opened :: Env -> Object -> IO (App, Clock)
opened env context = do
    Chart.prepare env context
    inside <- path =<< JNI.call env context "getFilesDir" "()Ljava/io/File;" []
    outside <- path =<< JNI.call env context "getExternalFilesDir" "(Ljava/lang/String;)Ljava/io/File;" [L JNI.none]
    store <- openStore (inside <> "/chartta.sqlite")
    settings <- settingsFrom <$> readSettings store
    sheets <- sheetsUnder (Text.unpack outside <> "/maps")
    now <- getMonotonicTime
    state <- newIORef (started settings (Set.fromList ((.kind) <$> Map.elems sheets)) now)
    window <- newIORef Nothing
    let app = App{store, sheets, state, window}
    clock <- newClock app
    pure (app, clock)
    where
        path file = JNI.text env =<< JNI.call env file "getPath" "()Ljava/lang/String;" []

newClock :: App -> IO Clock
newClock app = do
    ended <- newEmptyMVar
    thread <- forkIO (forever tick `finally` putMVar ended ())
    pure Clock{thread, ended}
    where
        tick = do
            threadDelay 1000000
            now <- getMonotonicTime
            onMain (\env -> goOn env app (State.Ticked now))

closed :: Env -> (App, Clock) -> IO ()
closed env (app, clock) = do
    killThread clock.thread
    takeMVar clock.ended
    goOn env app State.WentAway
    leave env app
    closeStore app.store

happened :: Env -> App -> Event -> IO ()
happened env app = \case
    Created activity -> leave env app >> open env app activity
    Shown activity -> tell activity "onStart"
    Resumed activity -> tell activity "onResume"
    Paused activity -> tell activity "onPause"
    Hidden activity -> within activity (\_ -> goOn env app State.WentAway) >> tell activity "onStop"
    Destroyed activity -> within activity (\_ -> leave env app)
    Told activity number told -> within activity $ \_ -> do
        Overlay.heard env number told
            >>= traverse_
                ( goOn env app . \case
                    Overlay.Sized size -> State.Resized size
                    Overlay.Touches touch -> State.Touched touch
                    Overlay.Frame time -> State.Framed time
                )
        Chart.heard env number told
            >>= traverse_
                ( \case
                    Chart.Ready ready -> changing app $ \window -> do
                        state <- readIORef app.state
                        Chart.begin env window.chart ready state.camera (style app.sheets state.brightness)
                        kept <- JNI.keep env ready
                        pure window{ready = Just kept}
                    Chart.Styled styled -> do
                        changing app $ \window -> do
                            kept <- JNI.keep env styled
                            pure window{styled = Just kept}
                        present env app
                )
    Asked{} -> pure ()
    where
        tell activity name = within activity (\window -> Chart.lifecycle env window.chart name)
        -- The last events of an activity can come after another's first.
        within activity act =
            readIORef app.window
                >>= traverse_
                    ( \window -> do
                        its <- JNI.same env window.activity activity
                        when its (act window)
                    )

changing :: App -> (Window -> IO Window) -> IO ()
changing app change = readIORef app.window >>= traverse_ (\window -> change window >>= writeIORef app.window . Just)

-- | Fills an activity with the map and what lies over it.
open :: Env -> App -> Object -> IO ()
open env app activity = do
    -- Keeps both clear of Android's bars.
    frame <- JNI.new env "android/widget/FrameLayout" "(Landroid/content/Context;)V" [L activity]
    JNI.run env frame "setFitsSystemWindows" "(Z)V" [Z True]
    chart <- Chart.create env activity
    overlay <- Overlay.create env activity
    let Overlay over = overlay
    for_ [chart.view, over] $ \view -> JNI.run env frame "addView" "(Landroid/view/View;)V" [L view]
    kept <- JNI.keep env activity
    writeIORef
        app.window
        (Just Window{activity = kept, chart, overlay, ready = Nothing, styled = Nothing, shows = nothing})
    JNI.run env activity "setContentView" "(Landroid/view/View;)V" [L frame]
    where
        nothing = Shows{drawn = Nothing, camera = Nothing, brightness = Nothing, contours = Nothing, awaiting = False}

-- | Lets go of the window there is, if any.
leave :: Env -> App -> IO ()
leave env app =
    readIORef app.window
        >>= traverse_
            ( \window -> do
                writeIORef app.window Nothing
                for_ ["onPause", "onStop", "onDestroy"] (Chart.lifecycle env window.chart)
                let Overlay over = window.overlay
                traverse_ (JNI.release env) window.ready
                traverse_ (JNI.release env) window.styled
                traverse_ (JNI.release env) [window.activity, window.chart.view, window.chart.listener, over]
            )

-- | Takes an event of the core's, and shows and saves what comes of it.
goOn :: Env -> App -> State.Event -> IO ()
goOn env app event = do
    before <- readIORef app.state
    let (after, settings) = step event before
        awaited = case event of State.Framed _ -> True; _ -> False
    writeIORef app.state after
    when awaited (changing app (\window -> pure window{shows = window.shows{awaiting = False}}))
    present env app
    writeSettings app.store settings

-- | Tells the window what it doesn't show yet.
present :: Env -> App -> IO ()
present env app = do
    state <- readIORef app.state
    changing app $ \window -> do
        let shows = window.shows
            now = screen state
        unless (shows.drawn == Just now) (Overlay.draw env window.overlay (drawing now))
        camera <- telling window.ready shows.camera state.camera (Chart.look env)
        brightness <- telling window.styled shows.brightness state.brightness (Chart.dim env)
        contours <-
            telling
                window.styled
                shows.contours
                (mapOf state.mode).contours
                (\styled -> Chart.reveal env styled (contourLayers app.sheets))
        when (moving state && not shows.awaiting) (Overlay.nextFrame env window.overlay)
        pure
            window
                { shows =
                    Shows{drawn = Just now, camera, brightness, contours, awaiting = moving state || shows.awaiting}
                }
    where
        telling (Just to) known value act | known /= Just value = Just value <$ act to value
        telling _ known _ _ = pure known
