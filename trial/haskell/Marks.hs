{-# LANGUAGE OverloadedStrings #-}

-- | chartta's marks on the map as Android bitmaps, each drawn once.
module Marks (Mark (..), Shape (..), Ink (..), symbols, picture, letters) where

import Data.Foldable (for_)
import Data.Int (Int32)
import Data.Text (Text)

import JNI (Env, Object, Value (..))
import JNI qualified

data Ink = Green | Blue | Black
    deriving (Eq)

-- | Lengths are in dp.
data Shape
    = Ring Ink Float Float Float Float
    | -- | Filled with the first, and its outline in the second, this wide.
      Closed Ink Ink Float [(Float, Float)]
    | Open Ink Float [(Float, Float)]

data Mark = Mark
    { name :: Text
    , size :: Float
    , shapes :: [Shape]
    }

-- | As app/lib/ui has them; the cup and the parking sign are left out.
symbols :: [Mark]
symbols =
    [ Mark "waypoint" 10 [Ring Green 5 5 3.375 3.25]
    , Mark "night" 20 [Closed Black Green 2 (scaled [(0.08, 0.85), (0.5, 0.15), (0.92, 0.85)]), Closed Green Green 0 (scaled [(0.5, 0.48), (0.36, 0.85), (0.64, 0.85)])]
    , Mark "start" 20 [Ring Green 4.8 10 3.4 2, arrow 0.45 0.95]
    , Mark "end" 20 [Ring Green 15.2 10 3.4 2, arrow 0.05 0.55]
    , Mark "chevron" 14 [Open Green 2.5 [(2.1, 10.5), (7, 4.2), (11.9, 10.5)]]
    , Mark "here" 32 (Ring Blue 16 16 7.5 3 : Ring Blue 16 16 0.9 1.8 : [Open Blue 3 [at side x y | (x, y) <- line] | side <- [-1, 1], line <- antler])
    ]
  where
    scaled = map (\(x, y) -> (20 * x, 20 * y))
    arrow from to =
        let neck = to - 0.375
         in Closed Black Green 1.5 (scaled [(from, 0.4), (neck, 0.4), (neck, 0.25), (to, 0.5), (neck, 0.75), (neck, 0.6), (from, 0.6)])
    at side x y = (16 + side * x, 16 + y - 1.5)
    antler = [[(3, -5.2), (5.7, -9.3), (6, -14)], [(6.3, -10.5), (3.5, -13)], [(6.8, -8.5), (10.5, -10.5)]]

colour :: Ink -> Int32
colour ink = case ink of
    Green -> fromIntegral (0xff33ff33 :: Integer)
    Blue -> fromIntegral (0xff2cf0ec :: Integer)
    Black -> fromIntegral (0xff000000 :: Integer)

-- | A bitmap of this many dp, on a screen of this density, and what draws on it.
bitmap :: Env -> Float -> Float -> Float -> (Object -> IO ()) -> IO Object
bitmap env density width height draw = do
    config <- JNI.string env "ARGB_8888"
    argb <- JNI.callStatic env "android/graphics/Bitmap$Config" "valueOf" "(Ljava/lang/String;)Landroid/graphics/Bitmap$Config;" [L config] :: IO Object
    made <- JNI.callStatic env "android/graphics/Bitmap" "createBitmap" "(IILandroid/graphics/Bitmap$Config;)Landroid/graphics/Bitmap;" [I (px width), I (px height), L argb]
    canvas <- JNI.new env "android/graphics/Canvas" "(Landroid/graphics/Bitmap;)V" [L made]
    JNI.run env canvas "scale" "(FF)V" [F density, F density]
    draw canvas
    pure made
  where
    px = ceiling . (* density)

-- | A width of 0 fills.
paint :: Env -> Ink -> Float -> IO Object
paint env ink width = do
    made <- JNI.new env "android/graphics/Paint" "(I)V" [I 1]
    JNI.run env made "setColor" "(I)V" [I (colour ink)]
    if width > 0
        then do
            stroke <- JNI.string env "STROKE"
            style <- JNI.callStatic env "android/graphics/Paint$Style" "valueOf" "(Ljava/lang/String;)Landroid/graphics/Paint$Style;" [L stroke] :: IO Object
            JNI.run env made "setStyle" "(Landroid/graphics/Paint$Style;)V" [L style]
            JNI.run env made "setStrokeWidth" "(F)V" [F width]
        else pure ()
    pure made

picture :: Env -> Float -> Mark -> IO Object
picture env density mark = bitmap env density (size mark) (size mark) $ \canvas -> do
    let line points closed = do
            path <- JNI.new env "android/graphics/Path" "()V" []
            for_ (zip (True : repeat False) points) $ \(first, (x, y)) ->
                JNI.run env path (if first then "moveTo" else "lineTo") "(FF)V" [F x, F y]
            if closed then JNI.run env path "close" "()V" [] else pure ()
            pure path
        put path ink width = do
            with <- paint env ink width
            JNI.run env canvas "drawPath" "(Landroid/graphics/Path;Landroid/graphics/Paint;)V" [L path, L with]
        circle x y radius ink width = do
            with <- paint env ink width
            JNI.run env canvas "drawCircle" "(FFFLandroid/graphics/Paint;)V" [F x, F y, F radius, L with]
    for_ (shapes mark) $ \shape -> case shape of
        Ring ink x y radius width -> circle x y radius Black 0 >> circle x y radius ink width
        Closed inside ink width points -> do
            path <- line points True
            put path inside 0
            if width > 0 then put path ink width else pure ()
        Open ink width points -> line points False >>= \path -> put path ink width

-- | Text in chartta's typeface, on a backdrop of its own size: ink on paper.
letters :: Env -> Float -> Object -> Ink -> Ink -> Text -> IO Object
letters env density face ink paper content = do
    with <- paint env ink 0
    _ <- JNI.call env with "setTypeface" "(Landroid/graphics/Typeface;)Landroid/graphics/Typeface;" [L face] :: IO Object
    JNI.run env with "setTextSize" "(F)V" [F 14]
    text <- JNI.string env content
    width <- JNI.call env with "measureText" "(Ljava/lang/String;)F" [L text]
    bitmap env density width (14 * 0.95) $ \canvas -> do
        JNI.run env canvas "drawColor" "(I)V" [I (colour paper)]
        JNI.run env canvas "drawText" "(Ljava/lang/String;FFLandroid/graphics/Paint;)V" [L text, F 0, F (14 * 0.832), L with]
