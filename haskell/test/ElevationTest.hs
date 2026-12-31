module ElevationTest (tests) where

import Data.ByteString qualified as ByteString
import Data.Functor.Identity (runIdentity)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Word (Word32)
import System.IO (IOMode (ReadMode), SeekMode (AbsoluteSeek), hSeek, withBinaryFile)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck (choose, conjoin, forAll, testProperty)

import Chartta.Camera (Place (..))
import Chartta.Elevation
import Chartta.Tiles (Span (..), Tile (..))

-- | See README.md beside it.
taivaskero :: FilePath
taivaskero = "../app/test/elevation/taivaskero.pmtiles"

tests :: TestTree
tests =
    testGroup
        "Elevation"
        [ testCase "Pallas is on the tile that MML has it on" $
            fst (tileAt 14 Place{lat = 68, lon = 24.1}) @?= Tile{zoom = 14, column = 9288, row = 3920}
        , testCase "the equator at Greenwich is the corner of four tiles" $
            tileAt 1 Place{lat = 0, lon = 0} @?= (Tile{zoom = 1, column = 1, row = 1}, Within{east = 0, south = 0})
        , testCase "a color is red * 256 + green + blue / 256 - 32768 meters" $
            map (\color -> runIdentity (heightWithin 1 (\_ _ -> pure color) Within{east = 0.5, south = 0.5})) [0xff800000, 0xff832a00, 0xff7fff80]
                @?= [0, 810, -0.5]
        , testCase "a height is a pixel's own at its middle, and evenly between them" $
            map
                height
                [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.5, 0.5), (0.375, 0.25), (0, 0), (1, 1)]
                @?= [0, 10, 20, 15, 2.5, 0, 30]
        , testProperty "a height is never outside of the pixels' own" $
            forAll (choose (0, 1)) $ \east -> forAll (choose (0, 1)) $ \south ->
                let it = height (east, south) in conjoin [it >= 0, it <= 30]
        , testCase "an archive has a picture of the tile that a place is on, and none of others" $ do
            let summit = Place{lat = 68.07494, lon = 24.05362}
                helsinki = Place{lat = 60.17, lon = 24.94}
            found <- tilesFor taivaskero (Set.fromList [summit, helsinki])
            map (Map.keys . snd) found @?= [[summit]]
            bytes <- withBinaryFile taivaskero ReadMode $ \file -> do
                hSeek file AbsoluteSeek (fromIntegral (sum (map ((.offset) . fst) found)))
                ByteString.hGet file (sum (map ((.size) . fst) found))
            assertBool "WebP" ("RIFF" `ByteString.isPrefixOf` bytes && "WEBP" `ByteString.isPrefixOf` ByteString.drop 8 bytes)
        ]
    where
        height (east, south) = runIdentity (heightWithin 2 four Within{east, south})
        -- 0 and 10 m in the north, 20 and 30 in the south.
        four column row = pure (0xff800000 + 0x100 * fromIntegral (10 * column + 20 * row) :: Word32)
