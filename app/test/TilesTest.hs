module TilesTest (tests) where

import Codec.Compression.GZip (compress)
import Data.Bits (shiftR, (.|.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as Lazy
import Data.List (unfoldr)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import System.Directory (getTemporaryDirectory, removeFile)
import System.IO (hClose, openTempFile)
import Test.Tasty (TestTree, testGroup, withResource)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (choose, elements, forAll, ioProperty, listOf, testProperty, (===))

import Chartta.Tiles

tests :: TestTree
tests =
    testGroup
        "Tiles"
        [ testCase "a tile's number is the one of the specification" $ do
            [tileId Tile{zoom, column, row} | (zoom, column, row) <- [(0, 0, 0), (1, 0, 0), (1, 0, 1), (1, 1, 1), (1, 1, 0), (2, 0, 0)]]
                @?= [0 .. 5]
            tileId Tile{zoom = 12, column = 3423, row = 1763} @?= 19078479
        , testProperty "the tiles of a zoom have the numbers after those of the one before" $
            forAll (choose (0, 5)) $ \zoom ->
                let side = 2 ^ zoom - 1
                    before = sum [4 ^ z | z <- [0 .. zoom - 1]]
                 in Map.keys (Map.fromList [(tileId Tile{zoom, column, row}, ()) | column <- [0 .. side], row <- [0 .. side]])
                        === [before .. before + 4 ^ zoom - 1]
        , withResource temporary removeFile $ \file ->
            testProperty "each tile is found where it is, and no other, with leaves or without" $
                forAll (Map.fromList <$> listOf ((,) <$> choose (0, 84) <*> choose (1, 300))) $ \sizes ->
                    forAll (choose (1, 9)) $ \leaf -> forAll (elements [1, 2]) $ \packing -> ioProperty $ do
                        path <- file
                        let (bytes, spans) = archiveOf packing leaf sizes
                        ByteString.writeFile path bytes
                        found <- withArchive path $ \case
                            Nothing -> fail "no archive"
                            Just archive ->
                                traverse
                                    (\tile -> (tileId tile,) <$> find archive tile)
                                    [Tile{zoom, column, row} | zoom <- [0 .. 3], column <- [0 .. 2 ^ zoom - 1], row <- [0 .. 2 ^ zoom - 1]]
                        pure (Map.mapMaybe id (Map.fromList found) === spans)
        ]
    where
        temporary = do
            (path, handle) <- (`openTempFile` "tiles") =<< getTemporaryDirectory
            path <$ hClose handle

-- | An archive of tiles of these sizes by their numbers, with leaves of so
-- many each if they don't fit in one, and where each tile is in it.
archiveOf :: Int -> Int -> Map Int Int -> (ByteString, Map Int Span)
archiveOf packing perLeaf sizes = (header <> root <> leaves <> ByteString.replicate (sum sizes) 0, spans)
    where
        packed = if packing == 1 then id else Lazy.toStrict . compress . Lazy.fromStrict
        entries = [(tile, 1, at, size) | ((tile, size), at) <- zip (Map.toList sizes) (scanl (+) 0 (Map.elems sizes))]
        (root, leaves)
            | length entries <= perLeaf = (packed (directory entries), "")
            | otherwise =
                let groups = takeWhile (not . null) (unfoldr (Just . splitAt perLeaf) entries)
                    each' = packed . directory <$> groups
                    starts = scanl (+) 0 (ByteString.length <$> each')
                 in ( packed
                        ( directory
                            [ (first, 0, at, ByteString.length bytes)
                            | ((first, _, _, _) : _, bytes, at) <- zip3 groups each' starts
                            ]
                        )
                    , mconcat each'
                    )
        leavesAt = 127 + ByteString.length root
        tilesAt = leavesAt + ByteString.length leaves
        spans = Map.fromList [(tile, Span{offset = tilesAt + at, size}) | (tile, _, at, size) <- entries]
        header =
            mconcat
                [ "PMTiles\x03"
                , foldMap number [127, ByteString.length root, 0, 0, leavesAt, ByteString.length leaves, tilesAt, sum sizes, 0, 0, 0]
                , ByteString.pack [1, fromIntegral packing, 1, 4, 0, 3]
                , ByteString.replicate 25 0
                ]
        number value = ByteString.pack (take 8 (fromIntegral <$> iterate (`shiftR` 8) value))

-- | Each with its number, its run, where it is and its size.
directory :: [(Int, Int, Int, Int)] -> ByteString
directory entries =
    foldMap varint $
        length entries
            : zipWith (-) numbers (0 : numbers)
                <> [run | (_, run, _, _) <- entries]
                <> [size | (_, _, _, size) <- entries]
                <> zipWith place (Nothing : (Just <$> entries)) entries
    where
        numbers = [number | (number, _, _, _) <- entries]
        place before (_, _, at, _) = case before of
            Just (_, _, at', size) | at' + size == at -> 0
            _ -> at + 1

varint :: Int -> ByteString
varint value
    | value < 128 = ByteString.singleton (fromIntegral value)
    | otherwise = ByteString.cons (fromIntegral value .|. 128) (varint (value `shiftR` 7))
