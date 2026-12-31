-- | The sheets of map that the phone has (ARCHITECTURE.md, decision 4).
module Chartta.Sheets
    ( Sheet (..)
    , Held (..)
    , grids
    , sheetName
    , deepest
    , sheetsUnder
    , heldIn
    , newest
    , startAnew
    , deleteOld
    )
where

import Control.Monad (filterM)
import Data.ByteString qualified as ByteString
import Data.Foldable (traverse_)
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes, listToMaybe)
import Data.Ord (Down (..))
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Traversable (for)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, listDirectory, removePathForcibly)
import System.FilePath ((</>))
import System.IO (IOMode (ReadMode), withBinaryFile)
import Text.Read (readMaybe)

import Chartta.Archive (Kind (..), kindOf)

-- | The zooms of the grids that sheets are cut on, coarse to fine.
grids :: [Int]
grids = [0, 6, 9]

-- | One Web Mercator tile, and the tiles below it down to the next grid of
-- sheets. The one at zoom 0 is the overview of the world.
data Sheet = Sheet{zoom, column, row :: Int}
    deriving (Eq, Ord, Show)

-- | What the phone has of a sheet, and the app can draw.
data Held = Held
    { map :: FilePath
    , kind :: Kind
    , contours :: Maybe FilePath
      -- ^ None for a raster map, which has its own drawn in.
    , elevation :: Maybe FilePath
    }
    deriving (Eq, Show)

-- | Where a sheet is under the directory of sheets, and its name on the map.
sheetName :: Sheet -> Text
sheetName sheet = Text.intercalate "/" (Text.pack . show <$> [sheet.zoom, sheet.column, sheet.row])

-- | The zoom of a sheet's deepest vector tiles: down to the next grid, as the
-- pipeline cuts them.
deepest :: Sheet -> Int
deepest sheet
    | sheet.zoom < 6 = 5
    | sheet.zoom < 9 = 8
    | otherwise = 14

-- | Each sheet that there is a map of. The app keeps its sheets in the newest
-- of the directories under this one, which are named by when each was made.
sheetsUnder :: FilePath -> IO (Map Sheet Held)
sheetsUnder root =
    newest root >>= \case
        Nothing -> pure Map.empty
        Just directory -> do
            zooms <- numbered directory
            columns <- concat <$> traverse (\(zoom, path) -> below (zoom,) path) zooms
            sheets <- concat <$> traverse (\((zoom, column), path) -> below (Sheet zoom column) path) columns
            Map.fromList . catMaybes <$> for sheets (\(sheet, _) -> fmap (sheet,) <$> heldIn directory sheet)
    where
        below name path = fmap (\(n, there) -> (name n, there)) <$> numbered path

-- | What there is of a sheet, given the directory of all, if the app can draw
-- its map.
heldIn :: FilePath -> Sheet -> IO (Maybe Held)
heldIn directory sheet = do
    drawn <- kindAt map'
    traced <- kindAt contours
    measured <- doesFileExist elevation
    pure $ do
        kind <- drawn
        pure
            Held
                { map = map'
                , kind
                , contours = if (kind, traced) == (Vector, Just Vector) then Just contours else Nothing
                , elevation = if measured then Just elevation else Nothing
                }
    where
        file name = directory </> Text.unpack (sheetName sheet) </> name
        map' = file "map.pmtiles"
        contours = file "contours.pmtiles"
        elevation = file "elevation.pmtiles"
        kindAt path = do
            there <- doesFileExist path
            if there then kindOf <$> withBinaryFile path ReadMode (`ByteString.hGet` 127) else pure Nothing

-- | The newest of the directories of sheets under this one.
newest :: FilePath -> IO (Maybe FilePath)
newest root = fmap snd . listToMaybe . sortOn (Down . fst) <$> numbered root

-- | Makes a directory of sheets, at a path never used before: MapLibre
-- remembers what an archive at a path held. The time is in microseconds, and
-- names it.
startAnew :: FilePath -> Int -> IO FilePath
startAnew root now = do
    made <- numbered root
    let directory = root </> show (maximum (now : ((+ 1) . fst <$> made)))
    directory <$ createDirectoryIfMissing True directory

-- | Deletes all directories of sheets under this one but the newest.
deleteOld :: FilePath -> IO ()
deleteOld root = numbered root >>= traverse_ (removePathForcibly . snd) . drop 1 . sortOn (Down . fst)

-- | The directories with a number for a name in this one, if it is there.
numbered :: FilePath -> IO [(Int, FilePath)]
numbered path = do
    there <- doesDirectoryExist path
    names <- if there then listDirectory path else pure []
    filterM (doesDirectoryExist . snd) [(n, path </> name) | name <- names, Just n <- [readMaybe name]]
