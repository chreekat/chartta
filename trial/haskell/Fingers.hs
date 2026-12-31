{-# LANGUAGE OverloadedStrings #-}

-- | Has the map follow the fingers: a pan, and a pinch that only scales.
module Fingers (Fingers, still, follow, camera) where

import Control.Monad (forM, unless, when)
import Data.Foldable (for_)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Int (Int32)

import JNI (Env, Object, Value (..))
import JNI qualified
import Pinch (Hold (count), centerOf, hold, move)

data Fingers = Fingers
    { held :: IORef (Maybe Hold)
    , tracker :: IORef (Maybe Object)
    -- ^ How fast one finger moves; none once there were two.
    }

still :: IO Fingers
still = Fingers <$> newIORef Nothing <*> newIORef Nothing

-- | Moves the map, on a screen of this density, as this MotionEvent has it.
follow :: Env -> Float -> Object -> Fingers -> Object -> IO ()
follow env density chart fingers event = do
    action <- JNI.call env event "getActionMasked" "()I" [] :: IO Int32
    case action of
        0 -> do
            forget
            JNI.run env chart "cancelTransitions" "()V" []
            new <- JNI.callStatic env velocityTracker "obtain" "()Landroid/view/VelocityTracker;" [] :: IO Object
            track new
            writeIORef (tracker fingers) . Just =<< JNI.keep env new
            touching >>= writeIORef (held fingers) . Just
        2 -> do
            readIORef (tracker fingers) >>= mapM_ track
            touching >>= goOn
        1 -> do
            readIORef (tracker fingers) >>= mapM_ fling
            forget
        5 -> do
            forget
            touching >>= writeIORef (held fingers) . Just
        -- One leaves, but is still in the event.
        6 -> do
            touching >>= goOn
            writeIORef (held fingers) Nothing
        _ -> forget
  where
    forget = do
        writeIORef (held fingers) Nothing
        readIORef (tracker fingers) >>= mapM_ (\old -> JNI.run env old "recycle" "()V" [] >> JNI.release env old)
        writeIORef (tracker fingers) Nothing
    track to = JNI.run env to "addMovement" "(Landroid/view/MotionEvent;)V" [L event]
    touching = do
        n <- JNI.call env event "getPointerCount" "()I" [] :: IO Int32
        hold <$> forM [0 .. n - 1] (\i -> (,) <$> place "getX" i <*> place "getY" i)
    place name i = realToFrac <$> (JNI.call env event name "(I)F" [I i] :: IO Float)
    goOn now = do
        before <- readIORef (held fingers)
        writeIORef (held fingers) (Just now)
        for_ before $ \from -> when (count from == count now) (go from now)
    -- MapLibre's own zoomBy, given a point, centers the map on it instead.
    go from now = do
        center <- (,) <$> middle env density chart "getWidth" <*> middle env density chart "getHeight"
        let ((x, y), scale) = move center from now
        unless ((x, y) == center && scale == 1) $ do
            zoom <- JNI.call env chart "getZoom" "()D" []
            comes <- under env chart (x, y)
            nearer <-
                JNI.callStatic env "org/maplibre/android/camera/CameraUpdateFactory" "newLatLngZoom" "(Lorg/maplibre/android/geometry/LatLng;D)Lorg/maplibre/android/camera/CameraUpdate;" [L comes, D (zoom + logBase 2 scale)] :: IO Object
            JNI.run env chart "moveCamera" "(Lorg/maplibre/android/camera/CameraUpdate;)V" [L nearer]
    fling speed = do
        track speed
        JNI.run env speed "computeCurrentVelocity" "(I)V" [I 1000]
        x <- JNI.call env speed "getXVelocity" "()F" []
        y <- JNI.call env speed "getYVelocity" "()F" []
        -- As far as MapLibre's own goes in 1.2 s.
        when (abs x + abs y > (1000 :: Float)) $
            JNI.run env chart "scrollBy" "(FFJ)V" [F (0.28 * 1.2 * x), F (0.28 * 1.2 * y), J 1200]

-- | The map's zoom, and the latitude and longitude of its center.
camera :: Env -> Float -> Object -> IO [Double]
camera env density chart = do
    zoom <- JNI.call env chart "getZoom" "()D" []
    x <- middle env density chart "getWidth"
    y <- middle env density chart "getHeight"
    place <- under env chart (x, y)
    latitude <- JNI.call env place "getLatitude" "()D" []
    longitude <- JNI.call env place "getLongitude" "()D" []
    pure [zoom, latitude, longitude]

-- | Where the map's center is in its view, by the name of its size's method.
middle :: Env -> Float -> Object -> String -> IO Double
middle env density chart name = centerOf (realToFrac density) . realToFrac <$> (JNI.call env chart name "()F" [] :: IO Float)

-- | The place, a LatLng, under a point of the view.
under :: Env -> Object -> (Double, Double) -> IO Object
under env chart (x, y) = do
    projection <- JNI.call env chart "getProjection" "()Lorg/maplibre/android/maps/Projection;" [] :: IO Object
    point <- JNI.new env "android/graphics/PointF" "(FF)V" [F (realToFrac x), F (realToFrac y)]
    JNI.call env projection "fromScreenLocation" "(Landroid/graphics/PointF;)Lorg/maplibre/android/geometry/LatLng;" [L point]

velocityTracker :: String
velocityTracker = "android/view/VelocityTracker"
