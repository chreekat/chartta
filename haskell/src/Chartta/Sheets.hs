-- | The sheets of map that the phone has (ARCHITECTURE.md, decision 4).
module Chartta.Sheets (Sheet (..), Held (..), sheetName, deepest, sheetsUnder) where

import Control.Monad (filterM)
import Data.ByteString qualified as ByteString
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes)
import Data.Ord (Down (..))
import Data.Text (Text)
import Data.Text qualified as Text
import System.Directory (doesDirectoryExist, doesFileExist, listDirectory)
import System.FilePath ((</>))
import System.IO (IOMode (ReadMode), withBinaryFile)
import Text.Read (readMaybe)

import Chartta.Archive (Kind (..), kindOf)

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
sheetsUnder root = do
    made <- numbered root
    case sortOn (Down . fst) made of
        [] -> pure Map.empty
        (_, newest) : _ -> do
            zooms <- numbered newest
            columns <- concat <$> traverse (\(zoom, path) -> below (zoom,) path) zooms
            sheets <- concat <$> traverse (\((zoom, column), path) -> below (Sheet zoom column) path) columns
            Map.fromList . catMaybes <$> traverse archive sheets
    where
        below name path = fmap (\(n, there) -> (name n, there)) <$> numbered path
        archive (sheet, path) = do
            let file = path </> "map.pmtiles"
                lines' = path </> "contours.pmtiles"
            drawn <- kindAt file
            traced <- kindAt lines'
            pure $ do
                kind <- drawn
                pure
                    ( sheet
                    , Held
                        { map = file
                        , kind
                        , contours = if (kind, traced) == (Vector, Just Vector) then Just lines' else Nothing
                        }
                    )
        kindAt file = do
            there <- doesFileExist file
            if there then kindOf <$> withBinaryFile file ReadMode (`ByteString.hGet` 127) else pure Nothing

-- | The directories with a number for a name in this one, if it is there.
numbered :: FilePath -> IO [(Int, FilePath)]
numbered path = do
    there <- doesDirectoryExist path
    names <- if there then listDirectory path else pure []
    filterM (doesDirectoryExist . snd) [(n, path </> name) | name <- names, Just n <- [readMaybe name]]
