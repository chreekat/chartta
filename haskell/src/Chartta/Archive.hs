-- | What a map archive holds.
module Chartta.Archive (Kind (..), kindOf, credit) where

import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.Text (Text)

-- | What the tiles are, and so which style draws them. The credits show in
-- this order.
data Kind = Vector | Raster
    deriving (Eq, Ord, Show, Enum, Bounded)

-- | The kind of the PMTiles archive that begins with these 127 bytes, its
-- header; none if the app can't draw it.
kindOf :: ByteString -> Maybe Kind
kindOf header
    | not ("PMTiles\x03" `ByteString.isPrefixOf` header) = Nothing
    | otherwise = case ByteString.indexMaybe header 99 of
        Just 1 -> Just Vector
        -- PNG, JPEG and WebP.
        Just n | n `elem` [2, 3, 4] -> Just Raster
        _ -> Nothing

-- | The advisory that says whose a map is.
credit :: Kind -> Text
credit = \case
    Raster -> "MAP © MAANMITTAUSLAITOS"
    Vector -> "MAP © OPENSTREETMAP"
