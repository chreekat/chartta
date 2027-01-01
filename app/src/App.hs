-- | chartta on the phone: turns what Android says into the core's events, and
-- shows and saves what comes of them, all on Android's main thread.
module App (handler) where

import Application (Event (..), Handler, application, note)
import Control.Exception (IOException, onException, try)
import Control.Monad (unless, when, (<=<))
import Data.ByteString qualified as ByteString
import Data.Foldable (for_, traverse_)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Int (Int32)
import Data.List (partition)
import Data.Maybe (isJust, isNothing)
import Data.Text qualified as Text
import Data.Traversable (for)
import Database.SQLite3 (SQLError)
import JNI (Env, Object, Value (..))
import JNI qualified
import System.Directory (doesDirectoryExist)

import Chartta.Camera (Camera)
import Chartta.Course (Course)
import Chartta.Fetch (Failure (..), serviceIn)
import Chartta.Look (chromeInk)
import Chartta.Marks (Mark)
import Chartta.Settings (settingsFrom)
import Chartta.Shell (Screen (..), drawing, fieldIn)
import Chartta.State
    ( Effect (..)
    , State (..)
    , moving
    , pointMarks
    , routeCourse
    , screen
    , sight
    , started
    , step
    , whereabouts
    )
import Chartta.State qualified as State
import Chartta.Store (Store, closeStore, openStore, readPoints, readRoutes, readSettings, write)
import Chartta.Style (Whereabouts, style)
import Chartta.Symbols (symbols)
import Chartta.Tracking (Report (..), Trouble (..))
import Phone.Clock (clockNow, sinceStart)
import Phone.Elevation qualified as Elevation
import Phone.Field (Field (..))
import Phone.Field qualified as Field
import Phone.Map (Chart (..))
import Phone.Map qualified as Chart
import Phone.Overlay (Overlay (..))
import Phone.Overlay qualified as Overlay
import Phone.Position qualified as Position
import Phone.Sheets qualified as Sheets

data App = App
    { store :: Store
    , fetcher :: Sheets.Fetcher
    , state :: IORef State
    , window :: IORef (Maybe Window)
    , follower :: IORef (Maybe Position.Follower)
    }

-- | What an activity shows.
data Window = Window
    { activity :: Object
    , chart :: Chart
    , overlay :: Overlay
    , field :: Field
    , ready :: Maybe Object
      -- ^ The MapLibreMap.
    , styled :: Maybe Styled
    , shows :: Shows
    }

-- | MapLibre's Style, once it is loaded, and what it has been told since.
data Styled = Styled
    { object :: Object
    , brightness :: Maybe Double
    , here :: Maybe Whereabouts
    , marks :: [Mark]
    , course :: Maybe Course
    }

-- | What of the state a window has been told, once it has been.
data Shows = Shows
    { drawn :: Maybe Screen
    , camera :: Maybe Camera
    , awaiting :: Bool
      -- ^ The overlay is to tell of the next frame.
    }

handler :: Handler
handler = application opened happened closed

opened :: Env -> Object -> IO App
opened env context = do
    Chart.prepare env context
    inside <- path =<< JNI.call env context "getFilesDir" "()Ljava/io/File;" []
    outside <- path =<< JNI.call env context "getExternalFilesDir" "(Ljava/lang/String;)Ljava/io/File;" [L JNI.none]
    store <- openStore (inside <> "/chartta.sqlite")
    settings <- settingsFrom <$> readSettings store
    points <- readPoints store
    routes <- readRoutes store
    clock <- clockNow env
    -- Only adb can write there: README.md.
    service <- (serviceIn =<<) <$> optional (ByteString.readFile (Text.unpack outside <> "/chart.json"))
    -- And only it puts sheets there.
    beside <- doesDirectoryExist (Text.unpack outside <> "/maps")
    fetcher <- Sheets.fetcher service (Text.unpack (if beside && isNothing service then outside else inside) <> "/maps")
    state <- newIORef (started clock (isJust service) settings points routes)
    window <- newIORef Nothing
    follower <- newIORef Nothing
    pure App{store, fetcher, state, window, follower}
    where
        optional act = either (\(_ :: IOException) -> Nothing) Just <$> try act
        path file = JNI.text env =<< JNI.call env file "getPath" "()Ljava/lang/String;" []

closed :: Env -> App -> IO ()
closed env app = do
    goOn env app State.WentAway
    leave env app
    unfollow env app
    Sheets.stop app.fetcher
    closeStore app.store

unfollow :: Env -> App -> IO ()
unfollow env app = do
    readIORef app.follower >>= traverse_ (Position.unfollow env)
    writeIORef app.follower Nothing

happened :: Env -> App -> Event -> IO ()
happened env app = \case
    Created component -> do
        service <- Position.isFollower env component
        if service
            then do
                unfollow env app
                (follower, report) <-
                    -- Else it would stay, and following would never begin anew.
                    Position.follow env component `onException` JNI.run env component "stopSelf" "()V" []
                writeIORef app.follower (Just follower)
                goOn env app (State.Reported report)
            else leave env app >> open env app component
    Shown activity -> tell activity "onStart" >> within activity (\_ -> goOn env app State.CameUp)
    Resumed activity -> tell activity "onResume" >> within activity (\_ -> goOn env app State.CameToFront)
    Paused activity -> tell activity "onPause"
    Hidden activity -> within activity (\_ -> goOn env app State.WentAway) >> tell activity "onStop"
    Destroyed component -> do
        service <- Position.isFollower env component
        if service then unfollow env app else within component (\_ -> leave env app)
    Told component number told -> do
        -- The service tells of the position, whatever there is to see.
        Position.heard env number told >>= traverse_ (goOn env app . State.Reported)
        within component (\_ -> toldBy env app number told)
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

-- | What the views of the window told.
toldBy :: Env -> App -> Int32 -> Object -> IO ()
toldBy env app number told = do
    Overlay.heard env number told
        >>= traverse_
            ( goOn env app <=< \case
                Overlay.Sized size -> pure (State.Resized size)
                Overlay.Touches touch -> pure (State.Touched touch)
                Overlay.Frame time -> pure (State.Framed time)
                Overlay.Second time -> State.Ticked time <$> clockNow env
                Overlay.Keyboard high -> pure (State.Covered high)
            )
    Field.heard env number told >>= traverse_ (goOn env app . State.Entered)
    Chart.heard env number told
        >>= traverse_
            ( \case
                Chart.Ready ready -> do
                    Chart.begin env ready
                    changing app $ \window -> do
                        kept <- JNI.keep env ready
                        pure window{ready = Just kept}
                    present env app
                    restyled env app
                Chart.Styled styled -> do
                    changing app $ \window -> do
                        Chart.addSymbols env window.chart styled symbols
                        object <- JNI.keep env styled
                        pure
                            window
                                { styled =
                                    Just
                                        Styled
                                            { object
                                            , brightness = Nothing
                                            , here = Nothing
                                            , marks = []
                                            , course = Nothing
                                            }
                                }
                    present env app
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
    field <- Field.create env activity
    let Overlay over = overlay
        Field typed = field
    for_ [chart.view, over, typed] $ \view -> JNI.run env frame "addView" "(Landroid/view/View;)V" [L view]
    kept <- JNI.keep env activity
    writeIORef
        app.window
        (Just Window{activity = kept, chart, overlay, field, ready = Nothing, styled = Nothing, shows = nothing})
    JNI.run env activity "setContentView" "(Landroid/view/View;)V" [L frame]
    where
        nothing = Shows{drawn = Nothing, camera = Nothing, awaiting = False}

-- | Lets go of the window there is, if any.
leave :: Env -> App -> IO ()
leave env app =
    readIORef app.window
        >>= traverse_
            ( \window -> do
                writeIORef app.window Nothing
                for_ ["onPause", "onStop", "onDestroy"] (Chart.lifecycle env window.chart)
                let Overlay over = window.overlay
                    Field typed = window.field
                traverse_ (JNI.release env) window.ready
                traverse_ (JNI.release env . (.object)) window.styled
                traverse_ (JNI.release env) [window.activity, window.chart.view, window.chart.listener, over, typed]
            )

-- | Takes an event of the core's, shows what comes of it and does what it asks.
goOn :: Env -> App -> State.Event -> IO ()
goOn env app event = do
    before <- readIORef app.state
    let (after, effects) = step before event
        awaited = case event of State.Framed _ -> True; _ -> False
    writeIORef app.state after
    when awaited (changing app (\window -> pure window{shows = window.shows{awaiting = False}}))
    -- Whatever fails after it, a save is made.
    let (saves, others) = partition (\case Save _ -> True; _ -> False) effects
    traverse_ (perform env app) saves
    present env app
    traverse_ (perform env app) others

-- | Has the map draw the sheets there are now.
restyled :: Env -> App -> IO ()
restyled env app =
    readIORef app.window
        >>= traverse_
            ( \window -> for_ window.ready $ \ready -> do
                state <- readIORef app.state
                -- MapLibre refuses the use of a Style once another is on its
                -- way, and can tell of that one before this call has returned.
                writeIORef app.window (Just window{styled = Nothing})
                traverse_ (JNI.release env . (.object)) window.styled
                Chart.restyle env window.chart ready (style state.sheets state.brightness)
            )

perform :: Env -> App -> Effect -> IO ()
perform env app = \case
    Save changes ->
        try (write app.store changes) >>= \case
            Left (failure :: SQLError) -> do
                note env ("Not saved: " <> Text.pack (show failure))
                goOn env app State.SaveFailed
            Right () -> goOn env app (State.Saved changes)
    Refuse -> readIORef app.window >>= traverse_ (Field.refuse env . (.field))
    FindSheets -> do
        found <- Sheets.sheetsNow app.fetcher
        now <- sinceStart env
        goOn env app (State.Found now found)
    DrawSheets -> restyled env app
    Fetch number piece -> fetching number piece
    Renew number piece -> do
        window <- readIORef app.window
        saving <- maybe (pure True) (Sheets.savingData env . (.activity)) window
        if saving then fetched number env (Left DataSaved) else fetching number piece
    AskAbout number sheet ->
        Sheets.askAbout
            app.fetcher
            sheet
            (\env' outcome -> sinceStart env' >>= \now -> goOn env' app (State.Learned now number outcome))
    EmptyMaps -> Sheets.emptied app.fetcher
    Measure places -> Elevation.measure places (\env' found -> goOn env' app (State.Measured found))
    FollowPosition -> onActivity $ \activity -> do
        allowed <- Position.allowed env activity
        followed <- isJust <$> readIORef app.follower
        if not allowed
            then goOn env app (State.Reported (Unavailable Refused))
            else unless followed (Position.start env activity)
    AskForPosition -> onActivity (Position.ask env)
    where
        onActivity act = readIORef app.window >>= traverse_ (act . (.activity))
        fetching number piece =
            Sheets.fetch app.fetcher piece (\env' percent -> goOn env' app (State.Came number percent)) (fetched number)
        fetched number env' outcome = sinceStart env' >>= \now -> goOn env' app (State.Fetched now number outcome)

-- | Tells the window what it doesn't show yet, if anyone can see it: a phone
-- in a pocket has nothing to draw.
present :: Env -> App -> IO ()
present env app = do
    state <- readIORef app.state
    when state.inSight . changing app $ \window -> do
        let known = window.shows
            now = screen state
        unless (known.drawn == Just now) (Overlay.draw env window.overlay (drawing now))
        let asked = fieldIn now
            askedBefore = fieldIn =<< known.drawn
        unless (asked == askedBefore && fmap (.hue) known.drawn == Just now.hue) $
            Field.present env window.field askedBefore asked (chromeInk now.hue)
        camera <- telling window.ready known.camera (sight state) (Chart.look env)
        styled <- for window.styled $ \it -> do
            brightness <- telling (Just it.object) it.brightness state.brightness (Chart.dim env)
            let here = whereabouts state
            unless (here == it.here) (Chart.showHere env it.object here)
            let marks = pointMarks state
            unless (marks == it.marks) (Chart.showPoints env window.chart it.object it.marks marks)
            course <-
                telling
                    (Just it.object)
                    it.course
                    (routeCourse state)
                    (\object -> Chart.showCourse env window.chart object it.course)
            pure Styled{object = it.object, brightness, here, marks, course}
        when (moving state && not known.awaiting) (Overlay.nextFrame env window.overlay)
        pure
            window
                { styled
                , shows =
                    Shows{drawn = Just now, camera, awaiting = moving state || known.awaiting}
                }
    where
        telling (Just to) told value act | told /= Just value = Just value <$ act to value
        telling _ told _ _ = pure told
