-- | The view that lies over the map, shows what Haskell drew and hears the
-- fingers: Overlay.java.
module Phone.Overlay (Overlay (..), Heard (..), heard, create, draw, nextFrame) where

import Application (note)
import Data.Int (Int32)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Camera (Size (..))
import Chartta.Drawing (Shape)
import Chartta.Hand (Touch, touchFrom)
import Phone.Drawing (drawingFor)

newtype Overlay = Overlay Object

data Heard
    = Sized Size
    | Touches Touch
    | Frame Double
    | -- | Every second, while it can be seen.
      Second Double
    | -- | The keyboard is over so much of its bottom.
      Keyboard Double

-- | What Overlay.java told, by its number, if that is one of its own.
heard :: Env -> Int32 -> Object -> IO (Maybe Heard)
heard env number told = case number of
    0 ->
        JNI.fromDoubles env told >>= \case
            [width, height] -> pure (Just (Sized Size{width, height}))
            _ -> unknown
    1 -> JNI.fromDoubles env told >>= maybe unknown (pure . Just . Touches) . touchFrom
    2 ->
        JNI.fromDoubles env told >>= \case
            [time] -> pure (Just (Frame time))
            _ -> unknown
    3 ->
        JNI.fromDoubles env told >>= \case
            [time] -> pure (Just (Second time))
            _ -> unknown
    4 ->
        JNI.fromDoubles env told >>= \case
            [high] -> pure (Just (Keyboard high))
            _ -> unknown
    _ -> pure Nothing
    where
        unknown = Nothing <$ note env "Overlay.java told something that Haskell doesn't know"

-- | For an activity.
create :: Env -> Object -> IO Overlay
create env activity =
    Overlay
        <$> ( JNI.keep env
                =<< JNI.new env "net/chreekat/chartta/haskell/Overlay" "(Landroid/content/Context;)V" [L activity]
            )

draw :: Env -> Overlay -> [Shape] -> IO ()
draw env (Overlay view) shapes = do
    drawing <- drawingFor env view shapes
    JNI.run env view "draw" "(Lnet/chreekat/chartta/haskell/Drawing;)V" [L drawing]

-- | Has it tell when the display is next drawn.
nextFrame :: Env -> Overlay -> IO ()
nextFrame env (Overlay view) = JNI.run env view "nextFrame" "()V" []
