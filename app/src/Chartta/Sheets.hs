-- | The sheets of map that the phone has (ARCHITECTURE.md, decision 4).
module Chartta.Sheets
    ( Sheet (..)
    , Part (..)
    , partName
    , Held (..)
    , filesOf
    , Origin (..)
    , archiveFile
    , originFile
    , creditsOf
    , grids
    , sheetName
    , deepest
    , sheetsUnder
    , heldIn
    , newest
    , startAnew
    , deleteOld
    , deleteSuperseded
    )
where

import Control.Monad (filterM, guard)
import Data.Aeson (FromJSON (..), ToJSON (..), decodeStrict, object, withObject, (.:), (.=))
import Data.ByteString qualified as ByteString
import Data.Foldable (for_, traverse_)
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes, listToMaybe)
import Data.Ord (Down (..))
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Traversable (for)
import System.Directory
    ( createDirectoryIfMissing
    , doesDirectoryExist
    , doesFileExist
    , getModificationTime
    , listDirectory
    , removePathForcibly
    )
import System.FilePath (replaceExtension, (</>))
import System.IO (IOMode (ReadMode), withBinaryFile)
import Text.Read (readMaybe)

import Chartta.Archive (Kind (..), kindOf)
import Chartta.Credits (Attribution, Credit, creditsFor)

-- | The zooms of the grids that sheets are cut on, coarse to fine.
grids :: [Int]
grids = [0, 6, 9]

-- | One Web Mercator tile, and the tiles below it down to the next grid of
-- sheets. The one at zoom 0 is the overview of the world.
data Sheet = Sheet{zoom, column, row :: Int}
    deriving (Eq, Ord, Show)

-- | Which of a sheet's archives, the most needed first.
data Part = MapPart | ContoursPart | ElevationPart
    deriving (Eq, Ord, Show, Enum, Bounded)

-- | Its name in a manifest, and that of its files.
partName :: Part -> Text
partName = \case
    MapPart -> "map"
    ContoursPart -> "contours"
    ElevationPart -> "elevation"

-- | What the phone has of a sheet, and the app can draw.
data Held = Held
    { map :: FilePath
    , kind :: Kind
    , contours :: Maybe FilePath
      -- ^ None for a raster map, which has its own drawn in.
    , elevation :: Maybe FilePath
    , origins :: Map Part Origin
      -- ^ Of those archives that it is known of.
    }
    deriving (Eq, Show)

filesOf :: Held -> Map Part FilePath
filesOf held =
    Map.mapMaybe id $
        Map.fromList [(MapPart, Just held.map), (ContoursPart, held.contours), (ElevationPart, held.elevation)]

-- | What the service said of an archive, kept in a file beside it.
data Origin = Origin
    { sha256 :: Text
    , credits :: [Attribution]
    }
    deriving (Eq, Show)

instance FromJSON Origin where
    parseJSON = withObject "origin" $ \o -> Origin <$> o .: "sha256" <*> o .: "credits"

instance ToJSON Origin where
    toJSON origin = object ["sha256" .= origin.sha256, "credits" .= origin.credits]

-- | What an archive with this hash is kept as, in its sheet's directory. A
-- newer one goes to another path, as MapLibre remembers what an archive at a
-- path held. Those of before this, and those put there by hand, lack the hash.
archiveFile :: Part -> Text -> FilePath
archiveFile part sha256 = Text.unpack (partName part <> "-" <> sha256 <> ".pmtiles")

-- | Where the 'Origin' of the archive at this path is.
originFile :: FilePath -> FilePath
originFile = (`replaceExtension` "json")

-- | Every credit due for these sheets and the app.
creditsOf :: [Held] -> [Credit]
creditsOf sheets =
    creditsFor
        [ (Text.toUpper (partName part), maybe [] (.credits) (Map.lookup part held.origins))
        | part <- [minBound ..]
        , held <- sheets
        , part `Map.member` filesOf held
        ]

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
-- its map: the newest archive of each part that it can draw.
heldIn :: FilePath -> Sheet -> IO (Maybe Held)
heldIn directory sheet = do
    there <- archivesIn (directory </> Text.unpack (sheetName sheet))
    drawn <- first kindAt (there MapPart)
    traced <- first (fmap (\kind -> guard (kind == Just Vector)) . kindAt) (there ContoursPart)
    for drawn $ \(map', kind) -> do
        let held =
                Held
                    { map = map'
                    , kind
                    , contours = if kind == Vector then fst <$> traced else Nothing
                    , elevation = listToMaybe (there ElevationPart)
                    , origins = Map.empty
                    }
        origins <- traverse originOf (filesOf held)
        pure held{origins = Map.mapMaybe id origins}
    where
        first says = \case
            [] -> pure Nothing
            path : older -> says path >>= maybe (first says older) (pure . Just . (path,))
        kindAt path = kindOf <$> withBinaryFile path ReadMode (`ByteString.hGet` 127)
        originOf path = do
            said <- doesFileExist (originFile path)
            if said then decodeStrict <$> ByteString.readFile (originFile path) else pure Nothing

-- | The archives of each part in a sheet's directory, the newest first.
archivesIn :: FilePath -> IO (Part -> [FilePath])
archivesIn directory = do
    there <- doesDirectoryExist directory
    names <- if there then listDirectory directory else pure []
    found <- for [minBound ..] $ \part -> do
        let its name =
                name == partName part <> ".pmtiles"
                    || ((partName part <> "-") `Text.isPrefixOf` name && ".pmtiles" `Text.isSuffixOf` name)
        dated <- for (filter (its . Text.pack) names) $ \name ->
            (,directory </> name) <$> getModificationTime (directory </> name)
        pure (part, snd <$> sortOn (Down . fst) dated)
    pure (\part -> Map.findWithDefault [] part (Map.fromList found))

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

-- | Deletes the archives in the newest directory of sheets that a newer one
-- of the same sheet and part is held in place of.
deleteSuperseded :: FilePath -> IO ()
deleteSuperseded root = do
    sheets <- sheetsUnder root
    newest root >>= traverse_ (\directory -> for_ (Map.toList sheets) (\(sheet, held) -> only directory sheet held))
    where
        only directory sheet held = do
            there <- archivesIn (directory </> Text.unpack (sheetName sheet))
            for_ (Map.toList (filesOf held)) $ \(part, file) ->
                for_ (filter (/= file) (there part)) $ \old ->
                    traverse_ removePathForcibly [old, originFile old]

-- | The directories with a number for a name in this one, if it is there.
numbered :: FilePath -> IO [(Int, FilePath)]
numbered path = do
    there <- doesDirectoryExist path
    names <- if there then listDirectory path else pure []
    filterM (doesDirectoryExist . snd) [(n, path </> name) | name <- names, Just n <- [readMaybe name]]
