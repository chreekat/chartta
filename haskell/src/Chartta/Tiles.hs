-- | Where the tiles of a PMTiles archive are in its file
-- (https://github.com/protomaps/PMTiles, spec v3).
module Chartta.Tiles (Archive, Tile (..), Span (..), withArchive, deepestZoom, find, tileId) where

import Codec.Compression.GZip (decompress)
import Control.Monad (guard, replicateM)
import Control.Monad.Trans.State.Strict (StateT (..), evalStateT)
import Data.Bits (shiftL, shiftR, testBit, xor, (.&.), (.|.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as Lazy
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import System.IO (Handle, IOMode (ReadMode), SeekMode (AbsoluteSeek), hSeek, withBinaryFile)

-- | An open one.
data Archive = Archive
    { file :: Handle
    , header :: ByteString
    }

-- | Row 0 is the north one.
data Tile = Tile{zoom, column, row :: Int}
    deriving (Eq, Ord, Show)

-- | Bytes of a file.
data Span = Span{offset, size :: Int}
    deriving (Eq, Show)

-- | Gives the archive at a path to an action, or nothing if there is none that
-- can be read.
withArchive :: FilePath -> (Maybe Archive -> IO a) -> IO a
withArchive path act = withBinaryFile path ReadMode $ \file -> do
    header <- ByteString.hGet file 127
    act
        ( Archive{file, header}
            <$ guard ("PMTiles\x03" `ByteString.isPrefixOf` header && ByteString.length header == 127)
        )

-- | Of its tiles.
deepestZoom :: Archive -> Int
deepestZoom archive = fromIntegral (ByteString.index archive.header 101)

-- | Where a tile is, if the archive has it. It fails on an archive that is
-- broken.
find :: Archive -> Tile -> IO (Maybe Span)
find archive tile = go (3 :: Int) (Span (number 8) (number 16))
    where
        wanted = tileId tile
        -- The numbers of the header are 8 bytes, the lowest first.
        number at = ByteString.foldr (\byte rest -> rest `shiftL` 8 .|. fromIntegral byte) 0 (slice at 8 archive.header)
        go levels place = do
            hSeek archive.file AbsoluteSeek (fromIntegral place.offset)
            packed <- ByteString.hGet archive.file place.size
            entries <- maybe (fail "a directory of tiles can't be read") pure (directory =<< unpacked packed)
            case Map.lookupLE wanted entries of
                Just (_, Entry 0 leaf) | levels > 0 -> go (levels - 1) leaf{offset = number 40 + leaf.offset}
                Just (first, Entry run its) | wanted < first + run -> pure (Just its{offset = number 56 + its.offset})
                _ -> pure Nothing
        unpacked bytes = case ByteString.index archive.header 97 of
            1 -> Just bytes
            2 -> Just (Lazy.toStrict (decompress (Lazy.fromStrict bytes)))
            _ -> Nothing

slice :: Int -> Int -> ByteString -> ByteString
slice at size = ByteString.take size . ByteString.drop at

-- | How many tiles from its own on have these bytes. With none, the bytes are
-- those of a directory of the tiles from there on.
data Entry = Entry Int Span

-- | A directory's entries by the number of their first tile.
directory :: ByteString -> Maybe (Map Int Entry)
directory = evalStateT $ do
    count <- varint
    -- Each entry takes four bytes at least.
    StateT $ \rest -> guard (count <= ByteString.length rest) >> Just ((), rest)
    let every = replicateM count varint
    steps <- every
    runs <- every
    sizes <- every
    offsets <- every
    let spans = drop 1 (scanl next (Span 0 0) (zip offsets sizes))
        -- 0 says that it comes right after the one before.
        next before (offset, size) =
            Span{offset = if offset == 0 then before.offset + before.size else offset - 1, size}
    pure (Map.fromList (zip (drop 1 (scanl (+) 0 steps)) (zipWith Entry runs spans)))

-- | Seven bits a byte, the lowest first; the eighth says that more come.
varint :: StateT ByteString Maybe Int
varint = go 0
    where
        go up = do
            byte <- StateT ByteString.uncons
            let bits = fromIntegral (byte .&. 0x7f) `shiftL` up
            if testBit byte 7 && up < 56 then (bits .|.) <$> go (up + 7) else pure bits

-- | A tile's number: zoom by zoom, each along a Hilbert curve.
tileId :: Tile -> Int
tileId tile = sum [4 ^ zoom | zoom <- [0 .. tile.zoom - 1]] + along (tile.zoom - 1) tile.column tile.row
    where
        along bit column row
            | bit < 0 = 0
            | otherwise = (quarter `shiftL` (2 * bit)) + along (bit - 1) column' row'
            where
                east = (column `shiftR` bit) .&. 1
                south = (row `shiftR` bit) .&. 1
                quarter = (3 * east) `xor` south
                mirrored value = ((1 `shiftL` bit) - 1) - (value .&. ((1 `shiftL` bit) - 1))
                (column', row')
                    | south == 1 = (column, row)
                    | east == 1 = (mirrored row, mirrored column)
                    | otherwise = (row, column)
