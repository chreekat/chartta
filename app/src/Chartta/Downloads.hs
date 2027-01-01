-- | Which sheets the display needs, and what to fetch next of those the phone
-- lacks. One archive comes at a time, so that on a slow connection the one
-- needed most gets all of it.
module Chartta.Downloads
    ( Needed (..)
    , neededBy
    , Piece (..)
    , Downloads (..)
    , Coming (..)
    , noDownloads
    , want
    , comes
    , ended
    , askAnew
    , trouble
    , mapPercent
    )
where

import Data.List (find, nub)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map

import Chartta.Archive (Kind (..))
import Chartta.Camera (Camera (..), Size (..), View (..), viewOf)
import Chartta.Fetch (Failure (..), Part (..))
import Chartta.Sheets (Held (..), Sheet (..), grids)

-- | Sheets that the display needs, the most needed first, and which of them
-- are at its center.
data Needed = Needed
    { center :: [Sheet]
      -- ^ Coarse to fine.
    , all :: [Sheet]
      -- ^ These at the center, then the rest, coarse to fine.
    }
    deriving (Eq, Show)

-- | A grid's sheets are needed once the display is no larger than a few of
-- them.
neededBy :: Size -> Camera -> Needed
neededBy size camera
    | size.width <= 0 || size.height <= 0 = Needed{center = [], all = []}
    | otherwise = Needed{center, all = nub (center <> concatMap around zooms)}
    where
        zooms = filter ((<= camera.zoom) . fromIntegral) grids
        view = viewOf size camera
        center = [sheet zoom (tile zoom view.x) (row zoom view.y) | zoom <- zooms]
        around zoom =
            [ sheet zoom column r
            | r <- [row zoom (view.y - view.high) .. row zoom (view.y + view.high)]
              -- No more than once around the world.
            , column <- take (2 ^ zoom) [tile zoom (view.x - view.wide) .. tile zoom (view.x + view.wide)]
            ]
        sheet zoom column r = Sheet{zoom, column = column `mod` 2 ^ zoom, row = r}
        tile zoom at = floor (at * 2 ^ zoom)
        row zoom at = max 0 (min (2 ^ zoom - 1) (tile zoom at))

-- | One of the archives of a sheet.
data Piece = Piece{sheet :: Sheet, part :: Part}
    deriving (Eq, Ord, Show)

data Downloads = Downloads
    { coming :: Maybe Coming
    , number :: Int
      -- ^ How many pieces have been asked for, and so which this one is.
    , refused :: Map Piece Refusal
      -- ^ Those that the service answered for, but which didn't come.
    , silence :: Maybe Silence
      -- ^ From when the service gives no answer until it does.
    }
    deriving (Eq, Show)

-- | The piece that is on its way.
data Coming = Coming
    { piece :: Piece
    , percent :: Maybe Int
      -- ^ How much of it is here, once some has come.
    }
    deriving (Eq, Show)

data Refusal = Refusal
    { why :: Failure
    , until :: Double
      -- ^ When to ask again.
    }
    deriving (Eq, Show)

data Silence = Silence
    { pause :: Double
    , until :: Double
    }
    deriving (Eq, Show)

noDownloads :: Downloads
noDownloads = Downloads{coming = Nothing, number = 0, refused = Map.empty, silence = Nothing}

-- | Asks for the piece needed most at this time, of the sheets that the phone
-- lacks something of, unless another is on its way. That one is put off where
-- its sheet isn't needed any more, or for a more needed kind of archive, or
-- for a map at the center where it is not itself of the center. What of it is
-- here stays.
want :: Double -> Map Sheet Held -> Needed -> Downloads -> Downloads
want now sheets needed downloads = case (nextPiece now sheets needed downloads, downloads.coming) of
    (Just next, Just coming) | not (putOff next coming.piece) -> downloads
    (Just next, _) -> downloads{coming = Just Coming{piece = next, percent = Nothing}, number = downloads.number + 1}
    (Nothing, _) -> downloads
    where
        putOff next piece =
            piece.sheet `notElem` needed.all
                || piece.part > next.part
                || (next.part == MapPart && next.sheet `elem` needed.center && piece.sheet `notElem` needed.center)

-- | Every map before any contours, the finest first, and those before any
-- elevations, both only for the maps held.
nextPiece :: Double -> Map Sheet Held -> Needed -> Downloads -> Maybe Piece
nextPiece now sheets needed downloads
    | maybe False (\silence -> now < silence.until) downloads.silence = Nothing
    | otherwise =
        find due $
            [Piece{sheet, part = MapPart} | sheet <- needed.all, sheet `Map.notMember` sheets]
                <> [ Piece{sheet, part = ContoursPart}
                   | zoom <- reverse grids
                   , (sheet, held) <- there
                   , sheet.zoom == zoom
                   , held.kind == Vector
                   , held.contours == Nothing
                   ]
                <> [ Piece{sheet, part = ElevationPart}
                   | (sheet, held) <- there
                   , sheet.zoom == maximum grids
                   , held.elevation == Nothing
                   ]
    where
        there = [(sheet, held) | sheet <- needed.all, Just held <- [Map.lookup sheet sheets]]
        due piece = maybe True (\refusal -> now >= refusal.until) (Map.lookup piece downloads.refused)

-- | So much of the piece on its way is here, in percent: there is no trouble
-- with it any more, nor with the service.
comes :: Int -> Downloads -> Downloads
comes percent downloads = case downloads.coming of
    Nothing -> downloads
    Just coming ->
        downloads
            { coming = Just coming{percent = Just percent}
            , refused = Map.delete coming.piece downloads.refused
            , silence = Nothing
            }

-- | The piece on its way came at this time, or didn't.
ended :: Double -> Maybe Failure -> Downloads -> Downloads
ended now failure downloads = case downloads.coming of
    Nothing -> downloads
    Just coming -> case failure of
        Nothing -> answered{refused = Map.delete coming.piece downloads.refused}
        Just Interrupted -> answered
        Just NoAnswer ->
            let pause = maybe 10 (\silence -> min 60 (2 * silence.pause)) downloads.silence
             in answered{silence = Just Silence{pause, until = now + pause}}
        Just why -> answered{refused = Map.insert coming.piece Refusal{why, until = now + 600} downloads.refused}
    where
        answered = downloads{coming = Nothing, silence = Nothing}

-- | Waits no longer to ask for anything.
askAnew :: Downloads -> Downloads
askAnew downloads =
    downloads
        { refused = Map.map (\refusal -> Refusal{why = refusal.why, until = 0}) downloads.refused
        , silence = (\silence -> Silence{pause = silence.pause, until = 0}) <$> downloads.silence
        }

-- | Why the map isn't on the phone at the display's center, for the finest
-- sheet of it with such trouble.
trouble :: Map Sheet Held -> Needed -> Downloads -> Maybe Failure
trouble sheets needed downloads =
    case [why | sheet <- reverse needed.center, sheet `Map.notMember` sheets, Just why <- [with sheet]] of
        why : _ -> Just why
        [] -> Nothing
    where
        with sheet = case Map.lookup Piece{sheet, part = MapPart} downloads.refused of
            Just refusal -> Just refusal.why
            Nothing -> NoAnswer <$ downloads.silence

-- | How much of the map on its way is here, once some is.
mapPercent :: Downloads -> Maybe Int
mapPercent downloads = case downloads.coming of
    Just Coming{piece = Piece{part = MapPart}, percent} -> percent
    _ -> Nothing
