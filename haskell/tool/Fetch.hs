-- | Fetches a sheet with the app's own code, without a phone.
module Main (main) where

import Data.Aeson (encode, object, (.=))
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Network.HTTP.Client.TLS (newTlsManager)
import System.Environment (getArgs)
import System.Exit (die)

import Chartta.Fetch (fetchPart, serviceIn)
import Chartta.Sheets (Sheet (..))

main :: IO ()
main =
    getArgs >>= \case
        [url, key, zoom, column, row, directory]
            | Just service <- serviceIn (Lazy.toStrict (encode (object ["url" .= url, "key" .= key]))) -> do
                manager <- newTlsManager
                for_ [minBound ..] $ \part ->
                    fetchPart
                        manager
                        service
                        (Sheet (read zoom) (read column) (read row))
                        part
                        directory
                        (const (pure ()))
                        >>= putStrLn . ((show part <> ": ") <>) . either show (const "here")
        _ -> die "fetch <service URL> <key> <zoom> <column> <row> <directory>"
