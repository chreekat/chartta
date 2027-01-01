-- | Reads elevations from archives of tiles, with Android's decoder of images.
module Phone.Elevation (measure) where

import Application (note, onMain)
import Control.Exception (SomeException, displayException, try)
import Data.Foldable (for_)
import Data.Int (Int32)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Set (Set)
import Data.Text qualified as Text
import Data.Traversable (for)
import JNI (Env, Value (..))
import JNI qualified

import Chartta.Camera (Place)
import Chartta.Elevation (Within, heightWithin, tilesFor)
import Chartta.Tiles (Span (..))

-- | Tells the elevations of these places, by the archive that has them, a tile
-- at a time. All of it is on the main thread, but each tile, which takes a few
-- milliseconds, by itself, so that the display goes on between them.
measure :: Map FilePath (Set Place) -> (Env -> Map Place Double -> IO ()) -> IO ()
measure archives tell =
    for_ (Map.toList archives) $ \(path, places) -> onMain $ \env ->
        try (tilesFor path places) >>= \case
            Left failure -> note env ("elevations: " <> Text.pack (displayException (failure :: SomeException)))
            Right tiles -> for_ tiles $ \(at, there) -> onMain (\env' -> heights env' path at there >>= tell env')

heights :: Env -> FilePath -> Span -> Map Place Within -> IO (Map Place Double)
heights env path at there = do
    path' <- JNI.string env (Text.pack path)
    picture <-
        JNI.callStatic
            env
            "net/chreekat/chartta/haskell/Picture"
            "within"
            "(Ljava/lang/String;JI)Landroid/graphics/Bitmap;"
            [L path', J (fromIntegral at.offset), I (fromIntegral at.size)]
    decoded <- not <$> JNI.same env picture JNI.none
    if not decoded
        then Map.empty <$ note env "elevations: a tile can't be read"
        else do
            size <- JNI.call env picture "getWidth" "()I" []
            high <- JNI.call env picture "getHeight" "()I" []
            if size /= high
                then Map.empty <$ note env "elevations: a tile isn't square"
                else for there (heightWithin (fromIntegral (size :: Int32)) (color picture))
    where
        color picture column row =
            fromIntegral @Int32
                <$> JNI.call env picture "getPixel" "(II)I" [I (fromIntegral column), I (fromIntegral row)]
