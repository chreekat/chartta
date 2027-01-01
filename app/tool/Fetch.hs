-- | Brings a sheet up to date with the app's own code, without a phone.
module Main (main) where

import Data.Aeson (encode, object, (.=))
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Data.Map.Strict qualified as Map
import Data.Text qualified as Text
import Network.HTTP.Client.TLS (newTlsManager)
import System.Environment (getArgs)
import System.Exit (die)
import System.FilePath ((</>))

import Chartta.Fetch (askAbout, fetchPart, serviceIn)
import Chartta.Sheets (Held (..), Origin (..), Sheet (..), heldIn, sheetName)

main :: IO ()
main =
    getArgs >>= \case
        [url, key, zoom, column, row, directory]
            | Just service <- serviceIn (Lazy.toStrict (encode (object ["url" .= url, "key" .= key]))) -> do
                manager <- newTlsManager
                let sheet = Sheet (read zoom) (read column) (read row)
                hashes <- either (die . show) pure =<< askAbout manager service sheet directory
                held <- maybe Map.empty (.origins) <$> heldIn directory sheet
                for_ (Map.toList hashes) $ \(part, hash) ->
                    if fmap (.sha256) (Map.lookup part held) == Just hash
                        then putStrLn (show part <> ": the same")
                        else
                            fetchPart
                                manager
                                service
                                sheet
                                part
                                (directory </> Text.unpack (sheetName sheet))
                                (const (pure ()))
                                >>= putStrLn . ((show part <> ": ") <>) . either show (const "here")
        _ -> die "fetch <service URL> <key> <zoom> <column> <row> <directory of sheets>"
