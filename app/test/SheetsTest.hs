module SheetsTest (tests) where

import Data.Aeson (Value (..), decode, encode)
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as ByteString
import Data.Foldable (toList)
import Data.List (isInfixOf, sort)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (posixSecondsToUTCTime)
import System.Directory
    ( createDirectory
    , createDirectoryIfMissing
    , getTemporaryDirectory
    , listDirectory
    , removePathForcibly
    , setModificationTime
    )
import System.FilePath (takeDirectory, takeFileName, (</>))
import System.IO (hClose, openTempFile)
import Test.Tasty (TestTree, testGroup, withResource)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))

import Chartta.Archive
import Chartta.Credits (Attribution (..), Credit (..))
import Chartta.Sheets
import Chartta.Style

-- | A header that says only what the tiles are.
header :: Int -> ByteString.ByteString
header tiles =
    "PMTiles\x03" <> ByteString.replicate 91 0 <> ByteString.singleton (fromIntegral tiles) <> ByteString.replicate 27 0

world, coarse, fine :: Sheet
world = Sheet{zoom = 0, column = 0, row = 0}
coarse = Sheet{zoom = 6, column = 36, row = 15}
fine = Sheet{zoom = 9, column = 290, row = 122}

tests :: TestTree
tests =
    testGroup
        "Sheets"
        [ testCase "an archive says whether its tiles are images" $ do
            map (kindOf . header) [1, 2, 3, 4] @?= [Just Vector, Just Raster, Just Raster, Just Raster]
            kindOf (header 0) @?= Nothing
            kindOf "" @?= Nothing
            kindOf (ByteString.replicate 127 1) @?= Nothing
        , withResource temporary removePathForcibly $ \directory ->
            testCase "the sheets are those of the newest directory that the app can draw" $ do
                root <- directory
                let put path content = do
                        createDirectoryIfMissing True (takeDirectory (root </> path))
                        ByteString.writeFile (root </> path) content
                sheetsUnder (root </> "none") >>= (@?= Map.empty)
                put "9/9/290/122/map.pmtiles" (header 1)
                put "10/0/0/0/map.pmtiles" (header 1)
                put "10/9/290/122/map.pmtiles" (header 2)
                put "10/9/290/122/contours.pmtiles" (header 1)
                put "10/9/290/125/map.pmtiles" (header 1)
                put "10/9/290/125/contours.pmtiles" (header 1)
                put "10/9/290/125/elevation.pmtiles" (header 2)
                put "10/9/290/123/elevation.pmtiles" (header 2)
                put "10/9/290/124/map.pmtiles" "half"
                put "10/notes/1/1/map.pmtiles" (header 1)
                found <- sheetsUnder root
                found
                    @?= Map.fromList
                        [ (world, Held{map = root </> "10/0/0/0/map.pmtiles", kind = Vector, contours = Nothing, elevation = Nothing, origins = Map.empty})
                        , (fine, Held{map = root </> "10/9/290/122/map.pmtiles", kind = Raster, contours = Nothing, elevation = Nothing, origins = Map.empty})
                        , (fine{row = 125}, Held{map = root </> "10/9/290/125/map.pmtiles", kind = Vector, contours = Just (root </> "10/9/290/125/contours.pmtiles"), elevation = Just (root </> "10/9/290/125/elevation.pmtiles"), origins = Map.empty})
                        ]
        , withResource temporary removePathForcibly $ \directory ->
            testCase "the newest archive that the app can draw is held, and the older ones can be deleted" $ do
                root <- (</> "superseded") <$> directory
                let its = root </> "10/9/290/122"
                    put name seconds content = do
                        createDirectoryIfMissing True its
                        ByteString.writeFile (its </> name) content
                        setModificationTime (its </> name) (posixSecondsToUTCTime seconds)
                    mapNow = fmap (takeFileName . (.map)) . Map.lookup fine <$> sheetsUnder root
                put "map.pmtiles" 1 (header 1)
                put "map.json" 1 "{\"sha256\":\"a\",\"credits\":[]}"
                put "map-b.pmtiles" 2 (header 1)
                put "map-b.json" 2 "half"
                put "map-c.pmtiles" 3 (header 0)
                put "b.part" 3 ""
                mapNow >>= (@?= Just "map-b.pmtiles")
                fmap (.origins) . Map.lookup fine <$> sheetsUnder root >>= (@?= Just Map.empty)
                deleteSuperseded root
                sort <$> listDirectory its >>= (@?= ["b.part", "map-b.json", "map-b.pmtiles"])
        , testCase "data is credited once for all it is used for, and anyone's that may be there where nobody is credited" $ do
            let us = Attribution{owner = "Us", license = "Free", url = "us.example"}
                from credits = Origin{sha256 = "a", credits}
                sheet = (held Vector){contours = Just "/contours", origins = Map.fromList [(MapPart, from [us]), (ContoursPart, from [us])]}
                uses sheets = (.use) <$> creditsOf sheets
            uses [sheet] @?= ["CHARTTA", "MAP, CONTOURS", "MAP LETTERING"]
            uses [] @?= ["CHARTTA", "MAP LETTERING"]
            assertBool "the rest" ("ELEVATION, WALES" `elem` uses [sheet, held Vector])
        , withResource temporary removePathForcibly $ \directory ->
            testCase "a new directory of sheets is the newest, empty and the only one left, whatever the clock says" $ do
                root <- (</> "maps") <$> directory
                first <- startAnew root 100
                newest root >>= (@?= Just first)
                ByteString.writeFile (first </> "file") ""
                second <- startAnew root 90
                assertBool "another" (second /= first)
                newest root >>= (@?= Just second)
                deleteOld root
                listDirectory root >>= (@?= [takeFileName second])
                listDirectory second >>= (@?= [])
        , testCase "a raster sheet is one layer, between the background and what dims it" $
            layerIds (Map.singleton world (held Raster)) @?= ["background", "0/0/0", dimLayer, "course/line", "course/chevrons", "points", "here/accuracy", "here/ownpos"]
        , testCase "the finer sheets are over the coarser" $
            layerIds (Map.fromList [(sheet, held Raster) | sheet <- [fine, world, coarse]])
                @?= ["background", "0/0/0", "6/36/15", "9/290/122", dimLayer, "course/line", "course/chevrons", "points", "here/accuracy", "here/ownpos"]
        , testCase "contours are over the land's colors and under the water" $ do
            let sheets = Map.singleton fine (held Vector :: Held){contours = Just "/contours"}
                lines' = ["9/290/122/contours/contour", "9/290/122/contours/index_contour", "9/290/122/contours/contour_height"]
                (land, rest) = span (`notElem` lines') (layerIds sheets)
            last land @?= "9/290/122/military"
            take 4 rest @?= lines' <> ["9/290/122/water"]
        , testCase "contours come no closer together than the sheet has them" $ do
            let closest sheet =
                    [ last (toList steps)
                    | layer <- layersOf (Map.singleton sheet (held Vector :: Held){contours = Just "/contours"})
                    , KeyMap.lookup "id" layer == Just (String (sheetName sheet <> "/contours/contour"))
                    , Just (Array filter') <- [KeyMap.lookup "filter" layer]
                    , [_, Array remainder, _] <- [toList filter']
                    , [_, _, Array steps] <- [toList remainder]
                    ]
            map closest [world, coarse, fine] @?= [[Number 500], [Number 100], [Number 5]]
        , testCase "the style reaches no network" $ do
            let json = show (encode (style (Map.fromList [(world, held Vector), (fine, held Raster)]) 1))
            assertBool json (not ("http" `isInfixOf` json))
        , testCase "every layer of a vector sheet names its source and a layer in it" $
            [ (KeyMap.lookup "source" layer, KeyMap.member "source-layer" layer)
            | layer <- drop 1 (takeWhile ((/= Just (String dimLayer)) . KeyMap.lookup "id") (layersOf (Map.singleton fine (held Vector))))
            , (KeyMap.lookup "source" layer, KeyMap.member "source-layer" layer) /= (Just (String "9/290/122"), True)
            ]
                @?= []
        , testCase "at full brightness nothing is dimmed" $ dimness 1 @?= 0
        ]
    where
        temporary = do
            (path, handle) <- (`openTempFile` "sheets") =<< getTemporaryDirectory
            hClose handle
            removePathForcibly path
            createDirectory path
            pure path

-- | A sheet of a kind, without contours.
held :: Kind -> Held
held kind = Held{map = "/sheet", kind, contours = Nothing, elevation = Nothing, origins = Map.empty}

layersOf :: Map Sheet Held -> [KeyMap.KeyMap Value]
layersOf sheets = case decode (encode (style sheets 0.5)) of
    Just (Object o) | Just (Array layers) <- KeyMap.lookup "layers" o -> [layer | Object layer <- toList layers]
    _ -> []

layerIds :: Map Sheet Held -> [Text]
layerIds sheets =
    [name | layer <- layersOf sheets, Just (String name) <- [KeyMap.lookup "id" layer], not (Text.null name)]
