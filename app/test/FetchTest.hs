module FetchTest (tests) where

import Control.Concurrent
    ( MVar
    , forkFinally
    , forkIO
    , killThread
    , modifyMVar_
    , newEmptyMVar
    , newMVar
    , putMVar
    , readMVar
    , takeMVar
    )
import Control.Exception (bracket)
import Control.Monad (forever)
import Crypto.Hash (Digest, SHA256, hash)
import Data.Aeson (encode, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as Char8
import Data.ByteString.Lazy qualified as Lazy
import Data.List (sort)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Network.HTTP.Client (defaultManagerSettings, newManager)
import Network.Socket
import Network.Socket.ByteString (recv, sendAll)
import System.Directory
    ( createDirectory
    , createDirectoryIfMissing
    , doesFileExist
    , getTemporaryDirectory
    , listDirectory
    , removeFile
    , removePathForcibly
    )
import System.FilePath ((</>))
import System.IO (hClose, openTempFile)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertBool, testCase, (@?=))

import Chartta.Credits (Attribution (..))
import Chartta.Fetch
import Chartta.Sheets

fine :: Sheet
fine = Sheet{zoom = 9, column = 290, row = 122}

archive :: ByteString
archive = ByteString.pack (take 200_000 (cycle [0 .. 250]))

sha256 :: ByteString -> Text
sha256 bytes = Text.pack (show (hash bytes :: Digest SHA256))

us :: Attribution
us = Attribution{owner = "Us", license = "Free", url = "us.example"}

-- | What the archive is kept as.
kept :: FilePath
kept = archiveFile MapPart (sha256 archive)

manifest :: ByteString
manifest =
    Lazy.toStrict . encode $
        object
            [ "map"
                .= object
                    ["path" .= ("/v1/o/map" :: Text), "sha256" .= sha256 archive, "size" .= ByteString.length archive, "credits" .= [us]]
            ]

-- | What a server on this machine answers to the head of a request.
type Answer = ByteString -> [ByteString]

answered :: ByteString -> ByteString -> [ByteString]
answered status body =
    ["HTTP/1.1 " <> status <> "\r\nContent-Length: " <> Char8.pack (show (ByteString.length body)) <> "\r\n\r\n", body]

-- | From which byte on a request wants an archive.
start :: ByteString -> Int
start request = maybe 0 fst (Char8.readInt (ByteString.drop 6 (snd (ByteString.breakSubstring "bytes=" request))))

-- | The archive from where it is wanted, up to this byte, though all is
-- promised.
upTo :: Int -> ByteString -> [ByteString]
upTo end request =
    [ "HTTP/1.1 "
        <> (if from == 0 then "200 OK" else "206 Partial Content")
        <> "\r\nContent-Length: "
        <> Char8.pack (show (ByteString.length archive - from))
        <> "\r\n\r\n"
    , ByteString.drop from (ByteString.take end archive)
    ]
    where
        from = start request

data Server = Server
    { service :: Service
    , asked :: MVar [ByteString]
      -- ^ The heads of the requests, the last first.
    , directory :: FilePath
    , fetch :: IO (Either Failure ())
    }

-- | Runs a server that answers for the manifest, and to other requests so.
serving :: Answer -> (Server -> Assertion) -> Assertion
serving answer =
    servingAll
        (\request -> if ".json" `ByteString.isInfixOf` request then answered "200 OK" manifest else answer request)

servingAll :: Answer -> (Server -> Assertion) -> Assertion
servingAll answer act =
    bracket (socket AF_INET Stream defaultProtocol) close $ \listening -> do
        bind listening (SockAddrInet 0 (tupleToHostAddress (127, 0, 0, 1)))
        listen listening 5
        port <- socketPort listening
        asked <- newMVar []
        manager <- newManager defaultManagerSettings
        service <-
            maybe (fail "no service") pure . serviceIn . Lazy.toStrict . encode $
                object ["url" .= ("http://127.0.0.1:" <> show port), "key" .= ("secret" :: Text)]
        let one connection = do
                request <- headOf connection ""
                modifyMVar_ asked (pure . (request :))
                mapM_ (sendAll connection) (answer request)
            loop = forever $ do
                (connection, _) <- accept listening
                forkFinally (one connection) (const (close connection))
        bracket temporary removePathForcibly $ \directory ->
            bracket (forkIO loop) killThread $ \_ ->
                act
                    Server
                        { service
                        , asked
                        , directory
                        , fetch = fetchPart manager service fine MapPart directory (const (pure ()))
                        }
    where
        headOf connection so
            | "\r\n\r\n" `ByteString.isSuffixOf` so = pure so
            | otherwise = do
                more <- recv connection 4096
                if ByteString.null more then pure so else headOf connection (so <> more)

temporary :: IO FilePath
temporary = do
    (path, handle) <- (`openTempFile` "fetch") =<< getTemporaryDirectory
    hClose handle
    removeFile path
    createDirectory path
    pure path

tests :: TestTree
tests =
    testGroup
        "Fetch"
        [ testCase "a manifest names the archives, and what the app doesn't know is ignored" $ do
            let named = "{\"released\":\"2027\",\"map\":{\"path\":\"/v1/o/a\",\"sha256\":\"" <> digest <> "\",\"size\":3,\"zoom\":13,\"credits\":[{\"trademark\":\"Them\"},{\"owner\":\"Us\",\"license\":\"Free\",\"url\":\"us.example\",\"since\":1}]}}"
                digest = ByteString.replicate 64 97
            servedIn MapPart named @?= Right Served{path = "/v1/o/a", sha256 = Text.replicate 64 "a", size = 3, credits = [us]}
            servedIn ContoursPart named @?= Left NotServed
            servedIn ElevationPart named @?= Left NotServed
        , testCase "a manifest that lacks what the app needs isn't understood" $ do
            let archive' path digest = "{\"map\":{\"path\":\"" <> path <> "\",\"sha256\":\"" <> digest <> "\",\"size\":1}}"
                good = ByteString.replicate 64 97
            servedIn MapPart (archive' "/a" good) @?= Right Served{path = "/a", sha256 = Text.replicate 64 "a", size = 1, credits = []}
            [ servedIn MapPart text
              | text <-
                    [ "<html>"
                    , "{}"
                    , "{\"map\":{\"path\":\"/a\",\"sha256\":\"" <> good <> "\"}}"
                    , archive' "https://elsewhere/a" good
                    , archive' "/a" "../../../chartta.sqlite"
                    ]
              ]
                @?= replicate 5 (Left NotUnderstood)
        , testCase "an archive comes whole, with the key shown for each request" $
            serving (upTo maxBound) $ \server -> do
                server.fetch >>= (@?= Right ())
                sort <$> listDirectory server.directory >>= (@?= sort [kept, originFile kept])
                ByteString.readFile (server.directory </> kept) >>= assertBool "as it was" . (== archive)
                requests <- readMVar server.asked
                map (ByteString.isInfixOf "Authorization: Bearer secret\r\n") requests @?= [True, True]
        , testCase "what the service has of a sheet is told, and says whose an older app's archives are" $
            serving (upTo maxBound) $ \server -> do
                manager <- newManager defaultManagerSettings
                let its = server.directory </> Text.unpack (sheetName fine)
                    ask = askAbout manager server.service fine server.directory
                    origin = fmap (.origins) <$> heldIn server.directory fine
                    vector = "PMTiles\x03" <> ByteString.replicate 91 0 <> "\x01" <> ByteString.replicate 27 0
                ask >>= (@?= Right (Map.singleton MapPart (sha256 archive)))
                createDirectoryIfMissing True its
                ByteString.writeFile (its </> "map.pmtiles") vector
                mapM_ (\name -> ByteString.writeFile (its </> name) "") [Text.unpack (sha256 archive) <> ".part", "other.part"]
                _ <- ask
                origin >>= (@?= Just (Map.singleton MapPart Origin{sha256 = sha256 vector, credits = []}))
                sort <$> listDirectory its >>= (@?= sort [Text.unpack (sha256 archive) <> ".part", "map.json", "map.pmtiles"])
                servingAll
                    ( const . answered "200 OK" . Lazy.toStrict . encode $
                        object ["map" .= object ["path" .= ("/a" :: Text), "sha256" .= sha256 vector, "size" .= (127 :: Int), "credits" .= [us]]]
                    )
                    $ \same -> askAbout manager same.service fine server.directory >>= (@?= Right (Map.singleton MapPart (sha256 vector)))
                origin >>= (@?= Just (Map.singleton MapPart Origin{sha256 = sha256 vector, credits = [us]}))
        , testCase "a sheet that the service no longer has is no failure" $
            servingAll (const (answered "404 Not Found" "")) $ \server -> do
                manager <- newManager defaultManagerSettings
                askAbout manager server.service fine server.directory >>= (@?= Right Map.empty)
        , testCase "a connection lost halfway loses nothing: the next fetch asks for the rest" $
            serving (\request -> upTo (if start request == 0 then 120_000 else maxBound) request) $ \server -> do
                server.fetch >>= (@?= Left Interrupted)
                doesFileExist (server.directory </> kept) >>= (@?= False)
                server.fetch >>= (@?= Right ())
                requests <- readMVar server.asked
                [start request | request <- reverse requests, not (".json" `ByteString.isInfixOf` request)] @?= [0, 120_000]
                ByteString.readFile (server.directory </> kept) >>= assertBool "as it was" . (== archive)
        , testCase "a service that sends all of it again is taken at its word" $
            serving (\request -> upTo (if start request == 0 then 120_000 else 0) request) $ \server -> do
                server.fetch >>= (@?= Left Interrupted)
                servingAll (\request -> answered "200 OK" (if ".json" `ByteString.isInfixOf` request then manifest else archive)) $ \other -> do
                    manager <- newManager defaultManagerSettings
                    fetchPart manager other.service fine MapPart server.directory (const (pure ())) >>= (@?= Right ())
                    ByteString.readFile (server.directory </> kept) >>= assertBool "as it was" . (== archive)
        , testCase "a connection lost before anything came is no answer" $
            serving (upTo 0) $
                \server -> server.fetch >>= (@?= Left NoAnswer)
        , testCase "only a 404 says there is no such archive; a service in trouble gives no answer" $
            for2 [("404 Not Found", NotServed), ("401 Unauthorized", KeyRefused), ("503 Unavailable", NoAnswer), ("302 Found", NoAnswer)] $
                \(status, why) -> do
                    serving (const (answered status "")) $ \server -> server.fetch >>= (@?= Left why)
                    servingAll (const (answered status "")) $ \server -> server.fetch >>= (@?= Left why)
        , testCase "an archive that isn't what its hash says is damaged, and none of it is kept" $
            serving (const (answered "200 OK" (ByteString.reverse archive))) $ \server -> do
                server.fetch >>= (@?= Left Damaged)
                listDirectory server.directory >>= (@?= [])
        , testCase "a phone that can't write it says so" $
            serving (upTo maxBound) $ \server -> do
                manager <- newManager defaultManagerSettings
                ByteString.writeFile (server.directory </> "file") ""
                fetchPart manager server.service fine MapPart (server.directory </> "file") (const (pure ()))
                    >>= (@?= Left NotWritten)
        , testCase "a fetch that waits can be ended" $ do
            waiting <- newEmptyMVar
            serving (upTo 1000) $ \server -> do
                manager <- newManager defaultManagerSettings
                over <- newEmptyMVar
                thread <-
                    forkFinally
                        (fetchPart manager server.service fine MapPart server.directory (\_ -> putMVar waiting () >> newEmptyMVar >>= takeMVar))
                        (putMVar over . either (const "ended") (const "went on"))
                takeMVar waiting
                killThread thread
                takeMVar over >>= (@?= ("ended" :: Text))
                length <$> listDirectory server.directory >>= (@?= 1)
        ]
    where
        for2 = flip mapM_
