-- | The height of the ground, from an archive of Terrarium tiles as the
-- pipeline cuts it: images of heights, a pixel each.
module Chartta.Elevation (tileAt, Within (..), heightWithin, tilesFor) where

import Data.Bits (shiftR, (.&.))
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes)
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Traversable (for)
import Data.Word (Word32)

import Chartta.Camera (Place, World (..), worldOf)
import Chartta.Tiles (Span, Tile (..), deepestZoom, find, withArchive)

-- | Where in a tile something is: how far east and south, from 0 up to 1.
data Within = Within{east, south :: Double}
    deriving (Eq, Show)

-- | The tile of this zoom that a place is on, and where in it.
tileAt :: Int -> Place -> (Tile, Within)
tileAt zoom place = (Tile{zoom, column, row}, Within{east, south})
    where
        World x y = worldOf place
        (column, east) = split x
        (row, south) = split y
        split part = (whole, along - fromIntegral whole)
            where
                along = part * 2 ^ zoom
                whole = floor along

-- | The height in meters there in a tile, given how many pixels wide and high
-- it is, and what gives the color of one by its column and row. It is between
-- those of the four pixels around, by how near their middles are; at a tile's
-- edge, that of its own pixels.
heightWithin :: Monad m => Int -> (Int -> Int -> m Word32) -> Within -> m Double
heightWithin size color within = do
    north <- between <$> at column row <*> at (column + 1) row
    south <- between <$> at column (row + 1) <*> at (column + 1) (row + 1)
    pure (mix v (north u) (south u))
    where
        (column, u) = split within.east
        (row, v) = split within.south
        split part = (whole, along - fromIntegral whole)
            where
                along = part * fromIntegral size - 0.5
                whole = floor along
        at x y = meters <$> color (inside x) (inside y)
        inside = max 0 . min (size - 1)
        between a b part = mix part a b
        mix part a b = a + (b - a) * part

-- | What a color, 0xAARRGGBB, stands for.
meters :: Word32 -> Double
meters color = part 16 * 256 + part 8 + part 0 / 256 - 32768
    where
        part up = fromIntegral ((color `shiftR` up) .&. 0xff)

-- | The deepest tiles that an archive has for places, and where in them those
-- are.
tilesFor :: FilePath -> Set Place -> IO [(Span, Map Place Within)]
tilesFor path places = withArchive path $ \case
    Nothing -> fail "not an archive of tiles"
    Just archive -> do
        let byTile =
                Map.fromListWith
                    (<>)
                    [ (tile, Map.singleton place within)
                    | place <- Set.toList places
                    , let (tile, within) = tileAt (deepestZoom archive) place
                    ]
        catMaybes <$> for (Map.toList byTile) (\(tile, there) -> fmap (,there) <$> find archive tile)
