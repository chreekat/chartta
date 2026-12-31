{-# LANGUAGE OverloadedStrings #-}

-- | Has the map follow the fingers: a pan, and a pinch that only scales.
module Fingers (Fingers, still, follow) where

import Control.Monad (forM, unless, when)
import Data.Foldable (for_)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Int (Int32)

import JNI (Env, Object, Value (..))
import JNI qualified

data Fingers = Fingers
    { held :: IORef (Maybe Hold)
    , tracker :: IORef (Maybe Object)
    -- ^ How fast one finger moves; none once there were two.
    }

-- | The middle of the fingers, and how far they are from it, in pixels.
data Hold = Hold
    { count :: Int
    , middleX, middleY, apart :: Float
    }

still :: IO Fingers
still = Fingers <$> newIORef Nothing <*> newIORef Nothing

-- | Moves the map as this MotionEvent has it.
follow :: Env -> Object -> Fingers -> Object -> IO ()
follow env chart fingers event = do
    action <- JNI.call env event "getActionMasked" "()I" [] :: IO Int32
    case action of
        0 -> do
            forget
            JNI.run env chart "cancelTransitions" "()V" []
            new <- JNI.callStatic env velocityTracker "obtain" "()Landroid/view/VelocityTracker;" [] :: IO Object
            track new
            writeIORef (tracker fingers) . Just =<< JNI.keep env new
            hold >>= writeIORef (held fingers) . Just
        2 -> do
            readIORef (tracker fingers) >>= mapM_ track
            now <- hold
            before <- readIORef (held fingers)
            writeIORef (held fingers) (Just now)
            for_ before $ \from -> when (count from == count now) (move from now)
        1 -> do
            readIORef (tracker fingers) >>= mapM_ fling
            forget
        5 -> forget
        _ -> writeIORef (held fingers) Nothing
  where
    forget = do
        writeIORef (held fingers) Nothing
        readIORef (tracker fingers) >>= mapM_ (\old -> JNI.run env old "recycle" "()V" [] >> JNI.release env old)
        writeIORef (tracker fingers) Nothing
    track to = JNI.run env to "addMovement" "(Landroid/view/MotionEvent;)V" [L event]
    hold = do
        n <- JNI.call env event "getPointerCount" "()I" [] :: IO Int32
        places <- forM [0 .. n - 1] $ \i -> (,) <$> JNI.call env event "getX" "(I)F" [I i] <*> JNI.call env event "getY" "(I)F" [I i]
        let mean values = sum values / fromIntegral n
            x = mean (map fst places)
            y = mean (map snd places)
        pure (Hold (fromIntegral n) x y (mean [sqrt ((px - x) ^ (2 :: Int) + (py - y) ^ (2 :: Int)) | (px, py) <- places]))
    -- The place under the middle of the fingers stays there, at the new
    -- scale. MapLibre's own zoomBy, given a point, centers on it instead.
    move from now = do
        width <- JNI.call env chart "getWidth" "()F" []
        height <- JNI.call env chart "getHeight" "()F" []
        zoom <- JNI.call env chart "getZoom" "()D" []
        let scale = if count now > 1 && apart from > 1 && apart now > 1 then apart now / apart from else 1
            x = middleX from + (width / 2 - middleX now) / scale
            y = middleY from + (height / 2 - middleY now) / scale
        unless (x == width / 2 && y == height / 2 && scale == 1) $ do
            projection <- JNI.call env chart "getProjection" "()Lorg/maplibre/android/maps/Projection;" [] :: IO Object
            center <- JNI.new env "android/graphics/PointF" "(FF)V" [F x, F y]
            place <- JNI.call env projection "fromScreenLocation" "(Landroid/graphics/PointF;)Lorg/maplibre/android/geometry/LatLng;" [L center] :: IO Object
            camera <-
                JNI.callStatic env "org/maplibre/android/camera/CameraUpdateFactory" "newLatLngZoom" "(Lorg/maplibre/android/geometry/LatLng;D)Lorg/maplibre/android/camera/CameraUpdate;" [L place, D (zoom + realToFrac (logBase 2 scale))] :: IO Object
            JNI.run env chart "moveCamera" "(Lorg/maplibre/android/camera/CameraUpdate;)V" [L camera]
    fling speed = do
        track speed
        JNI.run env speed "computeCurrentVelocity" "(I)V" [I 1000]
        x <- JNI.call env speed "getXVelocity" "()F" []
        y <- JNI.call env speed "getYVelocity" "()F" []
        -- As far as MapLibre's own goes in 1.2 s.
        when (abs x + abs y > (1000 :: Float)) $
            JNI.run env chart "scrollBy" "(FFJ)V" [F (0.28 * 1.2 * x), F (0.28 * 1.2 * y), J 1200]

velocityTracker :: String
velocityTracker = "android/view/VelocityTracker"
