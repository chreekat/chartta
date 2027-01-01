-- | MapLibre's map view. The core has the camera and takes the gestures; this
-- only shows what it is told.
module Phone.Map
    ( Chart (..)
    , Heard (..)
    , prepare
    , create
    , heard
    , begin
    , restyle
    , lifecycle
    , look
    , dim
    , addSymbols
    , showHere
    , showPoints
    , showCourse
    )
where

import Application (note)
import Control.Monad (unless)
import Data.Aeson (Value, encode)
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Data.Int (Int32)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text.Encoding (decodeUtf8)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Camera (Camera (..), Place (..), Size (..))
import Chartta.Course (Course (..), chevron)
import Chartta.Marks (Mark (..))
import Chartta.Style
    ( Whereabouts
    , courseData
    , courseSource
    , dimLayer
    , dimness
    , hereData
    , hereSource
    , pointData
    , pointSource
    )
import Chartta.Symbols (Symbol (..))
import Phone.Drawing (drawingFor)

data Chart = Chart
    { view :: Object
    , listener :: Object
    }

data Heard
    = -- | The MapLibreMap, which can take a camera and a style from now on.
      Ready Object
    | -- | The Style.
      Styled Object

-- | Before any map is made, given the app's context.
prepare :: Env -> Object -> IO ()
prepare env context =
    JNI.runStatic
        env
        "org/maplibre/android/MapLibre"
        "getInstance"
        "(Landroid/content/Context;)Lorg/maplibre/android/MapLibre;"
        [L context]

-- | For an activity. MapEvents.java then tells how it goes.
create :: Env -> Object -> IO Chart
create env activity = do
    view <- JNI.keep env =<< JNI.new env mapView "(Landroid/content/Context;)V" [L activity]
    JNI.run env view "onCreate" "(Landroid/os/Bundle;)V" [L JNI.none]
    listener <-
        JNI.keep env
            =<< JNI.new env "net/chreekat/chartta/haskell/MapEvents" "(Landroid/content/Context;)V" [L activity]
    JNI.run
        env
        view
        "addOnDidFailLoadingMapListener"
        ("(L" <> mapView <> "$OnDidFailLoadingMapListener;)V")
        [L listener]
    JNI.run env view "getMapAsync" "(Lorg/maplibre/android/maps/OnMapReadyCallback;)V" [L listener]
    pure Chart{view, listener}

mapView :: String
mapView = "org/maplibre/android/maps/MapView"

-- | What MapEvents.java told, by its number, if that is one of its own.
heard :: Env -> Int32 -> Object -> IO (Maybe Heard)
heard env number told = case number of
    10 -> pure (Just (Ready told))
    11 -> pure (Just (Styled told))
    12 -> Nothing <$ (note env . ("the map failed: " <>) =<< JNI.text env told)
    _ -> pure Nothing

-- | Leaves nothing to MapLibre but to show the map.
begin :: Env -> Object -> IO ()
begin env ready = do
    settings <- JNI.call env ready "getUiSettings" "()Lorg/maplibre/android/maps/UiSettings;" [] :: IO Object
    JNI.run env settings "setAllGesturesEnabled" "(Z)V" [Z False]
    for_ ["Compass", "Logo", "Attribution"] $ \part ->
        JNI.run env settings ("set" <> part <> "Enabled") "(Z)V" [Z False]

-- | Has a MapLibreMap show this style. Its Style is 'heard' once that is
-- loaded.
restyle :: Env -> Chart -> Object -> Data.Aeson.Value -> IO ()
restyle env chart ready style = do
    json <- JNI.string env (decodeUtf8 (Lazy.toStrict (encode style)))
    builder <- JNI.new env "org/maplibre/android/maps/Style$Builder" "()V" []
    JNI.run env builder "fromJson" "(Ljava/lang/String;)Lorg/maplibre/android/maps/Style$Builder;" [L json]
    JNI.run
        env
        ready
        "setStyle"
        "(Lorg/maplibre/android/maps/Style$Builder;Lorg/maplibre/android/maps/Style$OnStyleLoaded;)V"
        [L builder, L chart.listener]

-- | Tells the view of its activity's life, by the name of its method.
lifecycle :: Env -> Chart -> String -> IO ()
lifecycle env chart name = JNI.run env chart.view name "()V" []

-- | Has a MapLibreMap show what this camera sees.
look :: Env -> Object -> Camera -> IO ()
look env ready camera = do
    center <- JNI.new env "org/maplibre/android/geometry/LatLng" "(DD)V" [D camera.center.lat, D camera.center.lon]
    position <-
        JNI.new
            env
            "org/maplibre/android/camera/CameraPosition"
            "(Lorg/maplibre/android/geometry/LatLng;DDD[D)V"
            [L center, D camera.zoom, D 0, D camera.bearing, L JNI.none]
    update <-
        JNI.callStatic
            env
            "org/maplibre/android/camera/CameraUpdateFactory"
            "newCameraPosition"
            "(Lorg/maplibre/android/camera/CameraPosition;)Lorg/maplibre/android/camera/CameraUpdate;"
            [L position]
            :: IO Object
    JNI.run env ready "moveCamera" "(Lorg/maplibre/android/camera/CameraUpdate;)V" [L update]

-- | Draws a Style's sheets at this brightness, at once.
dim :: Env -> Object -> Double -> IO ()
dim env styled brightness = do
    -- MapLibre would take 0.3 s over each change.
    transition <- JNI.new env "org/maplibre/android/style/layers/TransitionOptions" "(JJ)V" [J 0, J 0]
    JNI.run env styled "setTransition" "(Lorg/maplibre/android/style/layers/TransitionOptions;)V" [L transition]
    opacity <-
        JNI.callStatic env "java/lang/Float" "valueOf" "(F)Ljava/lang/Float;" [F (realToFrac (dimness brightness))]
            :: IO Object
    property <-
        JNI.callStatic
            env
            "org/maplibre/android/style/layers/PropertyFactory"
            "backgroundOpacity"
            "(Ljava/lang/Float;)Lorg/maplibre/android/style/layers/PropertyValue;"
            [L opacity]
            :: IO Object
    change env styled dimLayer property

-- | Gives a Style the pictures of these symbols, in place of any with their
-- names.
addSymbols :: Env -> Chart -> Object -> [Symbol] -> IO ()
addSymbols env chart styled symbols = for_ symbols $ \symbol -> do
    drawing <- drawingFor env chart.view symbol.shapes
    picture <-
        JNI.call env drawing "picture" "(DD)Landroid/graphics/Bitmap;" [D symbol.size.width, D symbol.size.height]
            :: IO Object
    name <- JNI.string env symbol.name
    JNI.run env styled "addImage" "(Ljava/lang/String;Landroid/graphics/Bitmap;)V" [L name, L picture]

-- | Shows where the phone is.
showHere :: Env -> Object -> Maybe Whereabouts -> IO ()
showHere env styled whereabouts = give env styled hereSource (hereData whereabouts)

-- | Shows the current route in a Style that shows another, if any.
showCourse :: Env -> Chart -> Object -> Maybe Course -> Course -> IO ()
showCourse env chart styled before now = do
    unless (fmap (.ink) before == Just now.ink) (addSymbols env chart styled [chevron now.ink])
    give env styled courseSource (courseData now)

-- | Shows these of the user's points in a Style that shows those.
showPoints :: Env -> Chart -> Object -> [Mark] -> [Mark] -> IO ()
showPoints env chart styled before now = do
    let named marks = Map.fromList [(mark.symbol.name, mark.symbol) | mark <- marks]
        had = named before
        needed = named now
    addSymbols env chart styled [symbol | (name, symbol) <- Map.toList needed, Map.lookup name had /= Just symbol]
    unless (pointData before == pointData now) (give env styled pointSource (pointData now))
    for_ (Map.keys (had `Map.difference` needed)) $ \name -> do
        name' <- JNI.string env name
        JNI.run env styled "removeImage" "(Ljava/lang/String;)V" [L name']

-- | Gives a source of a Style this GeoJSON to draw from.
give :: Env -> Object -> Text -> Data.Aeson.Value -> IO ()
give env styled sourceName places = do
    name <- JNI.string env sourceName
    source <-
        JNI.call env styled "getSource" "(Ljava/lang/String;)Lorg/maplibre/android/style/sources/Source;" [L name]
            :: IO Object
    json <- JNI.string env (decodeUtf8 (Lazy.toStrict (encode places)))
    JNI.run env source "setGeoJson" "(Ljava/lang/String;)V" [L json]

-- | Gives the layer of a Style with this id a PropertyValue.
change :: Env -> Object -> Text -> Object -> IO ()
change env styled name property = do
    name' <- JNI.string env name
    layer <-
        JNI.call env styled "getLayer" "(Ljava/lang/String;)Lorg/maplibre/android/style/layers/Layer;" [L name']
            :: IO Object
    properties <- JNI.array env "org/maplibre/android/style/layers/PropertyValue" [property]
    JNI.run env layer "setProperties" "([Lorg/maplibre/android/style/layers/PropertyValue;)V" [L properties]
