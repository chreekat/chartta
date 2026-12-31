{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Draws the sheets that lie in its directory on the phone's storage, in
-- chartta's style, with a route in chartta's own marks and a position that
-- changes each second. The log has how long MapLibre took for each frame, and
-- Haskell for each change.
module App (handler) where

import Control.Concurrent (ThreadId, forkIO, killThread, threadDelay)
import Control.Concurrent.MVar (MVar, newEmptyMVar, putMVar, takeMVar)
import Control.Exception (evaluate, finally)
import Control.Monad (forM, forever)
import Data.ByteString qualified as ByteString
import Data.Foldable (for_, traverse_)
import Data.IORef (IORef, modifyIORef', newIORef, readIORef, writeIORef)
import Data.List (sortOn)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Word (Word64)
import GHC.Clock (getMonotonicTimeNSec)
import System.Directory (doesDirectoryExist, doesFileExist, listDirectory)
import System.IO (IOMode (ReadMode), withBinaryFile)
import Text.Read (readMaybe)

import Application (Event (..), Handler, application, note, onMain)
import JNI (Env, Object, Value (..))
import JNI qualified
import Fingers (Fingers, camera, follow, still)
import Marks (Ink (..), Mark (..), letters, picture, symbols)

data App = App
    { shown :: IORef (Maybe Screen)
    , frames :: IORef [(Word64, [Double])]
    -- ^ When Haskell heard of each, how long its encoding and its drawing
    -- took, in seconds, and where the map was by then, the last first.
    , clock :: ThreadId
    , stopped :: MVar ()
    }

data Screen = Screen
    { view :: Object
    , events :: Object
    , here :: IORef (Maybe (Object, Object))
    -- ^ The sources of the position and of the disc around it.
    , ours :: IORef (Maybe Object)
    -- ^ The map, once there is one.
    , fingers :: Fingers
    , density :: Float
    }

handler :: Handler
handler = application started happened close

started :: Env -> Object -> IO App
started env context = do
    _ <- JNI.callStatic env "org/maplibre/android/MapLibre" "getInstance" "(Landroid/content/Context;)Lorg/maplibre/android/MapLibre;" [L context] :: IO Object
    shown' <- newIORef Nothing
    frames' <- newIORef []
    stopped' <- newEmptyMVar
    clock' <- forkIO (forever (threadDelay 1000000 >> beat shown' frames') `finally` putMVar stopped' ())
    pure (App shown' frames' clock' stopped')

-- | Moves the position on, and says how the frames of the last second went.
-- Java's main thread, which follows the fingers, only hands over the text.
beat :: IORef (Maybe Screen) -> IORef [(Word64, [Double])] -> IO ()
beat shown' frames' = do
    from <- getMonotonicTimeNSec
    let n = (from `div` 1000000000) `mod` 100
        at = (24.1 + 0.0002 * fromIntegral n, 68)
    place <- evaluate (feature [] (point at))
    disc <- evaluate (feature [] (circle at))
    written <- getMonotonicTimeNSec
    onMain $ \env -> do
        begun <- getMonotonicTimeNSec
        readIORef shown' >>= traverse_ (\screen -> readIORef (here screen) >>= traverse_ (\(placeSource, discSource) -> do
            for_ [(placeSource, place), (discSource, disc)] $ \(source, text) -> do
                json <- JNI.string env text
                JNI.run env source "setGeoJson" "(Ljava/lang/String;)V" [L json]
            done <- getMonotonicTimeNSec
            note env ("moved the position in us: " <> micros (written - from) <> " to write, " <> micros (done - begun) <> " on the main thread")))
        ended <- reverse <$> readIORef frames'
        writeIORef frames' []
        if null ended
            then pure ()
            else note env ("frames " <> Text.unwords [Text.intercalate ":" (micros end : [Text.pack (show (round (part * 1e6) :: Int)) | part <- took]) | (end, took) <- ended])
  where
    micros ns = Text.pack (show (ns `div` 1000))

type Place = (Double, Double)

-- | Longitude first, as GeoJSON has it.
route :: [Place]
route = [(24.1 + 0.05 * sin (1.1 * n), 67.88 + 0.012 * n) | n <- [1 .. 20]]

number :: Double -> Text
number = Text.pack . show

pair :: Place -> Text
pair (x, y) = "[" <> number x <> "," <> number y <> "]"

point :: Place -> Text
point place = "{\"type\":\"Point\",\"coordinates\":" <> pair place <> "}"

-- | Of about 20 m, as a fix under open sky.
circle :: Place -> Text
circle (x, y) =
    "{\"type\":\"Polygon\",\"coordinates\":[["
        <> Text.intercalate "," [pair (x + 0.00048 * cos a, y + 0.00018 * sin a) | i <- [0 .. 64 :: Int], let a = fromIntegral (i `mod` 64) * pi / 32]
        <> "]]}"

feature :: [(Text, Text)] -> Text -> Text
feature properties geometry =
    "{\"type\":\"Feature\",\"properties\":{"
        <> Text.intercalate "," ["\"" <> name' <> "\":" <> value | (name', value) <- properties]
        <> "},\"geometry\":" <> geometry <> "}"

collection :: [Text] -> Text
collection features = "{\"type\":\"FeatureCollection\",\"features\":[" <> Text.intercalate "," features <> "]}"

quoted :: Text -> Text
quoted content = "\"" <> content <> "\""

-- | Each waypoint's number, place and type.
waypoints :: [(Int, Place, Text)]
waypoints = [(n, place, kind n) | (n, place) <- zip [1 ..] route]
  where
    kind n
        | n == 1 = "start"
        | n == 20 = "end"
        | n `mod` 5 == 0 = "night"
        | otherwise = "waypoint"

label :: Int -> Text
label n = "W" <> Text.justifyRight 2 '0' (Text.pack (show n))

-- | Drawn over every sheet: the sources and the layers.
over :: ([Text], [Text])
over =
    ( [ source "disc" (feature [] (circle (24.1, 68)))
      , source "route" (feature [] ("{\"type\":\"LineString\",\"coordinates\":[" <> Text.intercalate "," (pair <$> route) <> "]}"))
      , source "place" (feature [] (point (24.1, 68)))
      , source "chevrons" (collection [feature [("turn", number (turn a b))] (point (middle a b)) | (a, b) <- zip route (drop 1 route)])
      , source "waypoints" (collection [feature [("symbol", quoted kind), ("label", quoted (label n)), ("side", if kind == "waypoint" then "-7" else "-12")] (point place) | (n, place, kind) <- waypoints])
      ]
    , [ "{\"id\":\"disc\",\"type\":\"fill\",\"source\":\"disc\",\"paint\":{\"fill-color\":\"#2cf0ec\",\"fill-opacity\":0.15}}"
      , "{\"id\":\"disc-line\",\"type\":\"line\",\"source\":\"disc\",\"paint\":{\"line-color\":\"#2cf0ec\",\"line-opacity\":0.6}}"
      , "{\"id\":\"route\",\"type\":\"line\",\"source\":\"route\",\"paint\":{\"line-color\":\"#33ff33\",\"line-width\":2.5}}"
      , marks "place" "\"here\"" ""
      , marks "chevrons" "\"chevron\"" ",\"icon-rotate\":[\"get\",\"turn\"],\"icon-rotation-alignment\":\"map\""
      , marks "waypoints" "[\"get\",\"symbol\"]" ""
      , "{\"id\":\"labels\",\"type\":\"symbol\",\"source\":\"waypoints\",\"layout\":{\"icon-image\":[\"get\",\"label\"],\"icon-anchor\":\"right\",\"icon-offset\":[\"match\",[\"get\",\"side\"],-7,[\"literal\",[-7,0]],[\"literal\",[-12,0]]],\"icon-allow-overlap\":true,\"icon-ignore-placement\":true}}"
      ]
    )
  where
    source name' json = quoted name' <> ":{\"type\":\"geojson\",\"data\":" <> json <> "}"
    marks name' image more =
        "{\"id\":" <> quoted name' <> ",\"type\":\"symbol\",\"source\":" <> quoted name' <> ",\"layout\":{\"icon-image\":" <> image
            <> ",\"icon-allow-overlap\":true,\"icon-ignore-placement\":true" <> more <> "}}"
    middle (x, y) (x', y') = ((x + x') / 2, (y + y') / 2)
    turn (x, y) (x', y') = atan2 ((x' - x) * cos (68 * pi / 180)) (y' - y) * 180 / pi

-- | The sheets under the directory, coarse to fine: where each is, and
-- whether its tiles are vectors.
sheetsIn :: FilePath -> IO [(FilePath, Bool)]
sheetsIn root = do
    there <- doesDirectoryExist root
    paths <- if there then concat <$> (listDirectory root >>= mapM (\zoom -> (\found -> [(z, path) | Just z <- [readMaybe zoom :: Maybe Int], path <- found]) <$> below 2 (root <> "/" <> zoom))) else pure []
    forM (sortOn fst paths) $ \(_, path) -> do
        header <- withBinaryFile path ReadMode (`ByteString.hGet` 127)
        pure (path, ByteString.index header 99 == 1)
  where
    below :: Int -> FilePath -> IO [FilePath]
    below 0 path = do
        let file = path <> "/map.pmtiles"
        found <- doesFileExist file
        pure [file | found]
    below n path = listDirectory path >>= fmap concat . mapM (\name' -> below (n - 1) (path <> "/" <> name'))

asset :: Env -> Object -> Text -> IO Text
asset env context name' = do
    assets <- JNI.call env context "getAssets" "()Landroid/content/res/AssetManager;" [] :: IO Object
    named <- JNI.string env name'
    stream <- JNI.call env assets "open" "(Ljava/lang/String;)Ljava/io/InputStream;" [L named] :: IO Object
    scanner <- JNI.new env "java/util/Scanner" "(Ljava/io/InputStream;Ljava/lang/String;)V" . (\code -> [L stream, L code]) =<< JNI.string env "UTF-8"
    end <- JNI.string env "\\A"
    _ <- JNI.call env scanner "useDelimiter" "(Ljava/lang/String;)Ljava/util/Scanner;" [L end] :: IO Object
    JNI.text env =<< JNI.call env scanner "next" "()Ljava/lang/String;" []

styled :: Env -> Object -> IO Text
styled env context = do
    root <- JNI.call env context "getExternalFilesDir" "(Ljava/lang/String;)Ljava/io/File;" [L JNI.none] :: IO Object
    path <- JNI.text env =<< JNI.call env root "getPath" "()Ljava/lang/String;" []
    sheets <- sheetsIn (Text.unpack path <> "/maps")
    note env ("sheets: " <> Text.pack (show (length sheets)) <> ", of vectors: " <> Text.pack (show (length (filter snd sheets))))
    vector <- Text.strip <$> asset env context "vector.json"
    raster <- Text.strip <$> asset env context "raster.json"
    let named = zip [Text.pack ("sheet-" <> show n) | n <- [1 :: Int ..]] sheets
        source (name', (file, isVector)) =
            quoted name' <> ":{\"type\":" <> (if isVector then "\"vector\"" else "\"raster\",\"tileSize\":256")
                <> ",\"url\":\"pmtiles://file://" <> Text.pack file <> "\"}"
        layers (name', (_, isVector)) = Text.replace "SOURCE" name' (if isVector then vector else raster)
    pure $
        "{\"version\":8,\"glyphs\":\"asset://glyphs/{fontstack}/{range}.pbf\",\"sources\":{"
            <> Text.intercalate "," ((source <$> named) <> fst over)
            <> "},\"layers\":["
            <> Text.intercalate "," ("{\"id\":\"background\",\"type\":\"background\",\"paint\":{\"background-color\":\"#000000\"}}" : (layers <$> named) <> snd over)
            <> "]}"

happened :: Env -> App -> Event -> IO ()
happened env app = \case
    Created activity -> do
        view' <- JNI.new env mapView "(Landroid/content/Context;)V" [L activity]
        JNI.run env view' "onCreate" "(Landroid/os/Bundle;)V" [L JNI.none]
        JNI.run env view' "setKeepScreenOn" "(Z)V" [Z True]
        -- Keeps the map clear of Android's bars, as in today's app.
        frame <- JNI.new env "android/widget/FrameLayout" "(Landroid/content/Context;)V" [L activity]
        JNI.run env frame "setFitsSystemWindows" "(Z)V" [Z True]
        JNI.run env frame "addView" "(Landroid/view/View;)V" [L view']
        JNI.run env activity "setContentView" "(Landroid/view/View;)V" [L frame]
        events' <- JNI.new env "net/chreekat/chartta/maptrial/MapEvents" "(Landroid/content/Context;)V" [L activity]
        screen <- Screen <$> JNI.keep env view' <*> JNI.keep env events' <*> newIORef Nothing <*> newIORef Nothing <*> still <*> densityOf env activity
        writeIORef (shown app) (Just screen)
        listen view' events' "addOnDidFailLoadingMapListener" (mapView <> "$OnDidFailLoadingMapListener")
        listen view' events' "addOnDidFinishRenderingMapListener" (mapView <> "$OnDidFinishRenderingMapListener")
        listen view' events' "addOnDidFinishRenderingFrameListener" (mapView <> "$OnDidFinishRenderingFrameListener")
        listen view' events' "getMapAsync" "org/maplibre/android/maps/OnMapReadyCallback"
    Shown _ -> tell "onStart"
    Resumed _ -> tell "onResume"
    Paused _ -> tell "onPause"
    Hidden _ -> tell "onStop"
    Destroyed _ -> gone env app
    Told activity 0 chart -> onScreen (\screen -> begin env activity screen chart)
    Told activity 1 style -> onScreen (\screen -> dress env activity screen style)
    Told _ 2 why -> note env . ("failed: " <>) =<< JNI.text env why
    Told _ 3 _ -> note env "map drawn"
    Told _ 4 times -> do
        took <- JNI.fromDoubles env times
        now <- getMonotonicTimeNSec
        there <- readIORef (shown app) >>= maybe (pure Nothing) (\screen -> readIORef (ours screen) >>= traverse (camera env (density screen)))
        modifyIORef' (frames app) ((now, took <> concat there) :)
    Told _ 5 touched -> onScreen (\screen -> readIORef (ours screen) >>= traverse_ (\chart -> follow env (density screen) chart (fingers screen) touched))
    Told _ 6 _ -> scaled "begins"
    Told _ 7 _ -> scaled "goes on"
    Told _ 8 _ -> scaled "ends"
    Told _ event _ -> unknown event
    Asked _ event _ _ -> unknown event
  where
    listen to with method interface = JNI.run env to method ("(L" <> interface <> ";)V") [L with]
    onScreen act = readIORef (shown app) >>= traverse_ act
    tell name' = onScreen $ \screen -> JNI.run env (view screen) name' "()V" []
    scaled what = getMonotonicTimeNSec >>= \now -> note env ("a pinch " <> what <> " at us: " <> Text.pack (show (now `div` 1000)))
    unknown event = fail ("an event that the app's Java does not have: " <> show event)

mapView :: String
mapView = "org/maplibre/android/maps/MapView"

-- | What compare asked to have otherwise, when it started the app.
tuning :: Env -> Object -> IO Text
tuning env activity = do
    intent <- JNI.call env activity "getIntent" "()Landroid/content/Intent;" [] :: IO Object
    key <- JNI.string env "tune"
    nothing <- JNI.string env ""
    extras <- JNI.call env intent "getExtras" "()Landroid/os/Bundle;" [] :: IO Object
    absent <- JNI.same env extras JNI.none
    if absent
        then pure ""
        else JNI.text env =<< JNI.call env extras "getString" "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;" [L key, L nothing]

-- | Pan and pinch alone, as chartta has them.
begin :: Env -> Object -> Screen -> Object -> IO ()
begin env activity screen chart = do
    settings <- JNI.call env chart "getUiSettings" "()Lorg/maplibre/android/maps/UiSettings;" [] :: IO Object
    for_ ["Rotate", "Tilt", "DoubleTap", "QuickZoom"] $ \gesture ->
        JNI.run env settings ("set" <> gesture <> "GesturesEnabled") "(Z)V" [Z False]
    tune <- tuning env activity
    note env ("tuned: " <> tune)
    if "noprefetch" `Text.isInfixOf` tune then JNI.run env chart "setPrefetchesTiles" "(Z)V" [Z False] else pure ()
    if "always" `Text.isInfixOf` tune
        then do
            name' <- JNI.string env "CONTINUOUS"
            mode <- JNI.callStatic env refresh "valueOf" ("(Ljava/lang/String;)L" <> refresh <> ";") [L name'] :: IO Object
            JNI.run env (view screen) "setRenderingRefreshMode" ("(L" <> refresh <> ";)V") [L mode]
        else pure ()
    writeIORef (ours screen) . Just =<< JNI.keep env chart
    if "own" `Text.isInfixOf` tune
        then JNI.run env (view screen) "setOnTouchListener" "(Landroid/view/View$OnTouchListener;)V" [L (events screen)]
        else JNI.run env chart "addOnScaleListener" "(Lorg/maplibre/android/maps/MapLibreMap$OnScaleListener;)V" [L (events screen)]
    -- For a swipe to go on for 1.2 s, about as today's app has it.
    JNI.run env settings "setFlingAnimationBaseTime" "(J)V" [J 950]
    centre <- JNI.new env "org/maplibre/android/geometry/LatLng" "(DD)V" [D 68, D 24.1]
    initial <-
        JNI.callStatic env "org/maplibre/android/camera/CameraUpdateFactory" "newLatLngZoom" "(Lorg/maplibre/android/geometry/LatLng;D)Lorg/maplibre/android/camera/CameraUpdate;" [L centre, D 10] :: IO Object
    JNI.run env chart "moveCamera" "(Lorg/maplibre/android/camera/CameraUpdate;)V" [L initial]
    json <- JNI.string env =<< styled env activity
    builder <- JNI.new env "org/maplibre/android/maps/Style$Builder" "()V" []
    JNI.run env builder "fromJson" "(Ljava/lang/String;)Lorg/maplibre/android/maps/Style$Builder;" [L json]
    JNI.run env chart "setStyle" "(Lorg/maplibre/android/maps/Style$Builder;Lorg/maplibre/android/maps/Style$OnStyleLoaded;)V" [L builder, L (events screen)]

refresh :: String
refresh = "org/maplibre/android/maps/renderer/MapRenderer$RenderingRefreshMode"

densityOf :: Env -> Object -> IO Float
densityOf env activity = do
    resources <- JNI.call env activity "getResources" "()Landroid/content/res/Resources;" [] :: IO Object
    metrics <- JNI.call env resources "getDisplayMetrics" "()Landroid/util/DisplayMetrics;" [] :: IO Object
    -- JNI.hs reads no fields; this is the density.
    JNI.callStatic env "android/util/TypedValue" "applyDimension" "(IFLandroid/util/DisplayMetrics;)F" [I 1, F 1, L metrics]

-- | Gives the style its images, and finds the sources that change.
dress :: Env -> Object -> Screen -> Object -> IO ()
dress env activity screen style = do
    from <- getMonotonicTimeNSec
    let one = density screen
    assets <- JNI.call env activity "getAssets" "()Landroid/content/res/AssetManager;" [] :: IO Object
    file <- JNI.string env "CharttaMono-Bold.ttf"
    face <- JNI.callStatic env "android/graphics/Typeface" "createFromAsset" "(Landroid/content/res/AssetManager;Ljava/lang/String;)Landroid/graphics/Typeface;" [L assets, L file]
    for_ symbols $ \mark -> add (name mark) =<< picture env one mark
    for_ waypoints $ \(n, _, _) ->
        -- One is in inverse video, as if chosen.
        add (label n) =<< letters env one face (if n == 10 then Black else Green) (if n == 10 then Green else Black) (label n)
    sources <- forM ["place", "disc"] $ \name' -> do
        named <- JNI.string env name'
        JNI.keep env =<< JNI.call env style "getSource" "(Ljava/lang/String;)Lorg/maplibre/android/style/sources/Source;" [L named]
    tune <- tuning env activity
    case sources of
        [place, disc] | not ("still" `Text.isInfixOf` tune) -> writeIORef (here screen) (Just (place, disc))
        _ -> pure ()
    until' <- getMonotonicTimeNSec
    note env ("drew the marks in us: " <> Text.pack (show ((until' - from) `div` 1000)))
  where
    add name' made = do
        named <- JNI.string env name'
        JNI.run env style "addImage" "(Ljava/lang/String;Landroid/graphics/Bitmap;)V" [L named, L made]

gone :: Env -> App -> IO ()
gone env app = readIORef (shown app) >>= traverse_ (\screen -> do
    writeIORef (shown app) Nothing
    for_ ["onPause", "onStop", "onDestroy"] $ \name' -> JNI.run env (view screen) name' "()V" []
    readIORef (here screen) >>= traverse_ (\(place, disc) -> traverse_ (JNI.release env) [place, disc])
    readIORef (ours screen) >>= traverse_ (JNI.release env)
    traverse_ (JNI.release env) [view screen, events screen])

close :: Env -> App -> IO ()
close env app = do
    killThread (clock app)
    takeMVar (stopped app)
    gone env app
