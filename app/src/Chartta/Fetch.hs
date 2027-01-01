-- | Fetching a sheet's archives from the chart service (chart/README.md).
module Chartta.Fetch
    ( Service (..)
    , serviceIn
    , Failure (..)
    , Served (..)
    , servedIn
    , fetchPart
    , askAbout
    )
where

import Control.Exception (Exception, IOException, bracket, handle, throwIO, try)
import Control.Monad (guard, unless, when)
import Crypto.Hash (Digest, SHA256, hashFinalize, hashInit, hashUpdate)
import Data.Aeson (FromJSON (..), eitherDecodeStrict, encode, withObject, (.!=), (.:), (.:?))
import Data.Aeson.Key qualified as Key
import Data.Aeson.Types (parseMaybe)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (for_)
import Data.IORef (newIORef, readIORef, writeIORef)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Network.HTTP.Client
    ( BodyReader
    , HttpException
    , Manager
    , Request (..)
    , Response (..)
    , brRead
    , parseRequest
    , responseTimeoutMicro
    , withResponse
    )
import Network.HTTP.Types (Status (..))
import System.Directory
    ( createDirectoryIfMissing
    , doesDirectoryExist
    , doesFileExist
    , getFileSize
    , listDirectory
    , removeFile
    , renameFile
    )
import System.FilePath (takeExtension, (</>))
import System.IO (Handle, IOMode (..), hClose, openBinaryFile)
import System.Timeout (timeout)

import Chartta.Credits (Attribution)
import Chartta.Sheets
    ( Held (..)
    , Origin (..)
    , Part (..)
    , Sheet
    , archiveFile
    , filesOf
    , heldIn
    , originFile
    , partName
    , sheetName
    )

-- | Where the sheets come from, and the key to show there.
data Service = Service{url :: Request, key :: Text}

-- | The service that a file of JSON names, by its @url@ and @key@.
serviceIn :: ByteString -> Maybe Service
serviceIn json = do
    (url, key) <- either (const Nothing) (parseMaybe named) (eitherDecodeStrict json)
    request <- parseRequest (Text.unpack url)
    guard (Text.all (\c -> c > ' ' && c <= '~') key)
    pure Service{url = request, key}
    where
        named = withObject "service" $ \o -> (,) <$> o .: "url" <*> o .: "key"

-- | Why an archive didn't come.
data Failure
    = KeyRefused
    | -- | The service has no such archive.
      NotServed
    | NoAnswer
    | -- | Some more of it came before the connection was lost.
      Interrupted
    | -- | It isn't what the app knows.
      NotUnderstood
    | Damaged
    | -- | The phone couldn't write it.
      NotWritten
    | -- | It can wait until Data Saver lets the phone use data freely.
      DataSaved
    deriving (Eq, Show, Enum, Bounded)

newtype Failed = Failed Failure
    deriving (Show)

instance Exception Failed

-- | An archive as the service names it.
data Served = Served
    { path :: Text
    , sha256 :: Text
      -- ^ Of its bytes, in hex.
    , size :: Integer
      -- ^ How many they are.
    , credits :: [Attribution]
    }
    deriving (Eq, Show)

instance FromJSON Served where
    parseJSON = withObject "archive" $ \o -> do
        credits <- o .:? "credits" .!= []
        served <-
            Served <$> o .: "path" <*> o .: "sha256" <*> o .: "size" <*> pure (mapMaybe (parseMaybe parseJSON) credits)
        -- The path must stay on the service, which alone is shown the key, and
        -- the hash becomes a file's name.
        unless ("/" `Text.isPrefixOf` served.path) (fail "not a path")
        unless (Text.length served.sha256 == 64 && Text.all hex served.sha256) (fail "not a hash")
        pure served
        where
            hex c = c `elem` ("0123456789abcdef" :: String)

-- | The archive that a sheet's manifest names for this part, if the sheet has
-- one.
servedIn :: Part -> ByteString -> Either Failure Served
servedIn part manifest = do
    fields <- either (const (Left NotUnderstood)) Right (eitherDecodeStrict manifest)
    maybe (Left NotUnderstood) (maybe (Left NotServed) Right) (parseMaybe archive fields)
    where
        archive = withObject "manifest" $ \o -> do
            always <- o .: "map"
            if part == MapPart then pure (Just always) else o .:? Key.fromText (partName part)

-- | How long the service may stay silent, in microseconds.
patience :: Int
patience = 30_000_000

-- | Fetches an archive of a sheet into this directory of its own, where it appears as
-- its 'archiveFile' only once it is whole, and tells whenever another percent of
-- it is there. After a failure, or an exception from another thread, the next
-- try takes up where this left off.
fetchPart :: Manager -> Service -> Sheet -> Part -> FilePath -> (Int -> IO ()) -> IO (Either Failure ())
fetchPart manager service sheet part directory tell = do
    gained <- newIORef Nothing
    let gain percent = do
            before <- readIORef gained
            when (before /= Just percent) $ do
                writeIORef gained (Just percent)
                tell percent
        lost = maybe NoAnswer (const Interrupted) <$> readIORef gained
    handle (\(_ :: IOException) -> Left <$> lost)
        . handle (\(_ :: HttpException) -> Left <$> lost)
        . handle (\(Failed why) -> if why == NoAnswer then Left <$> lost else pure (Left why))
        $ do
            manifest <- manifestOf manager service sheet
            served <- either (throwIO . Failed) pure (servedIn part manifest)
            writing (createDirectoryIfMissing True directory)
            -- Named by its hash, so that only its own bytes are ever added.
            let partial = directory </> Text.unpack served.sha256 <> ".part"
            complete manager service served partial gain
            let file = directory </> archiveFile part served.sha256
            writing (renameFile partial file)
            Right <$> noted file Origin{sha256 = served.sha256, credits = served.credits}

-- | Asks which archives the service has of a sheet, and tells their hashes:
-- none if it has no such sheet any more. Given the directory of all sheets, it
-- takes the service's word for whose the archives are that the phone has the
-- same of, and deletes what has come of any other.
askAbout :: Manager -> Service -> Sheet -> FilePath -> IO (Either Failure (Map Part Text))
askAbout manager service sheet directory =
    handle (\(_ :: IOException) -> pure (Left NoAnswer))
        . handle (\(_ :: HttpException) -> pure (Left NoAnswer))
        . handle (\(Failed why) -> pure (if why == NotServed then Right Map.empty else Left why))
        $ do
            manifest <- manifestOf manager service sheet
            served <- either (throwIO . Failed) pure (Map.fromList . concat <$> traverse (named manifest) [minBound ..])
            held <- writing (heldIn directory sheet)
            for_ held $ \its -> for_ (Map.toList (filesOf its)) $ \(part, file) -> do
                let before = Map.lookup part its.origins
                sha256 <- maybe (withFile file ReadMode sha256Of) (pure . (.sha256)) before
                let credits = case Map.lookup part served of
                        Just archive | archive.sha256 == sha256 -> archive.credits
                        _ -> maybe [] (.credits) before
                    after = Origin{sha256, credits}
                when (before /= Just after) (noted file after)
            dropParts [served'.sha256 | served' <- Map.elems served]
            pure (Right ((.sha256) <$> served))
    where
        named manifest part = case servedIn part manifest of
            Right served -> Right [(part, served)]
            Left NotServed -> Right []
            Left why -> Left why
        dropParts kept = writing $ do
            let its = directory </> Text.unpack (sheetName sheet)
            there <- doesDirectoryExist its
            names <- if there then listDirectory its else pure []
            for_ names $ \name ->
                when (takeExtension name == ".part" && Text.pack name `notElem` ((<> ".part") <$> kept)) $
                    removeFile (its </> name)

-- | Keeps what is known of the archive at this path.
noted :: FilePath -> Origin -> IO ()
noted file = writing . Lazy.writeFile (originFile file) . encode

manifestOf :: Manager -> Service -> Sheet -> IO ByteString
manifestOf manager service sheet = get manager service ("/v1/sheets/" <> sheetName sheet <> ".json") 0 (const whole)
    where
        whole body = ByteString.concat <$> chunks
            where
                chunks = next body >>= \chunk -> if ByteString.null chunk then pure [] else (chunk :) <$> chunks

-- | Fetches what this file lacks of an archive, and checks the whole.
complete :: Manager -> Service -> Served -> FilePath -> (Int -> IO ()) -> IO ()
complete manager service served partial gain = do
    there <- writing (doesFileExist partial)
    begun <- if there then writing (getFileSize partial) else pure 0
    when (begun < served.size) $
        get manager service served.path begun $ \from body -> do
            let go bytes file = do
                    chunk <- next body
                    unless (ByteString.null chunk) $ do
                        writing (ByteString.hPut file chunk)
                        let more = bytes + fromIntegral (ByteString.length chunk)
                        gain (fromIntegral (min 100 (100 * more `div` max 1 served.size)))
                        go more file
            withFile partial (if from == 0 then WriteMode else AppendMode) (go from)
    hash <- withFile partial ReadMode sha256Of
    size <- writing (getFileSize partial)
    when (size < served.size) (throwIO (Failed NoAnswer))
    unless (hash == served.sha256) $ do
        writing (removeFile partial)
        throwIO (Failed Damaged)

sha256Of :: Handle -> IO Text
sha256Of file = go hashInit
    where
        go context =
            writing (ByteString.hGet file 65536) >>= \chunk ->
                if ByteString.null chunk
                    then pure (Text.pack (show (hashFinalize context :: Digest SHA256)))
                    else go $! hashUpdate context chunk

-- | Hands over the answer to a request for this path from this byte on: from
-- which byte it is, and its body.
get :: Manager -> Service -> Text -> Integer -> (Integer -> BodyReader -> IO a) -> IO a
get manager service path' from act =
    withResponse request manager $ \response -> case response.responseStatus.statusCode of
        200 -> act 0 response.responseBody
        206 -> act from response.responseBody
        401 -> throwIO (Failed KeyRefused)
        404 -> throwIO (Failed NotServed)
        _ -> throwIO (Failed NoAnswer)
    where
        request =
            service.url
                { path = encodeUtf8 path'
                , requestHeaders =
                    [("Authorization", "Bearer " <> encodeUtf8 service.key), ("Accept-Encoding", "")]
                        <> [("Range", "bytes=" <> encodeUtf8 (Text.pack (show from)) <> "-") | from > 0]
                , redirectCount = 0
                , responseTimeout = responseTimeoutMicro patience
                }

-- | Does something with a file of the phone's.
writing :: IO a -> IO a
writing act = try act >>= either (\(_ :: IOException) -> throwIO (Failed NotWritten)) pure

-- | As 'withBinaryFile', but what the act throws passes as it is.
withFile :: FilePath -> IOMode -> (Handle -> IO a) -> IO a
withFile file mode = bracket (writing (openBinaryFile file mode)) (writing . hClose)

next :: BodyReader -> IO ByteString
next body = timeout patience (brRead body) >>= maybe (throwIO (Failed NoAnswer)) pure
