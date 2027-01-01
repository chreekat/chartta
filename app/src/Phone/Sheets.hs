-- | The thread that fetches sheets, one archive at a time, and what else is
-- done to their files.
module Phone.Sheets (Fetcher, fetcher, sheetsNow, fetch, askAbout, savingData, emptied, stop) where

import Application (note, onMain)
import Control.Concurrent (ThreadId, forkIOWithUnmask, killThread)
import Control.Exception
    ( SomeAsyncException
    , SomeException
    , displayException
    , fromException
    , mask_
    , throwIO
    , try
    , uninterruptibleMask_
    )
import Data.Foldable (traverse_)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Int (Int32)
import Data.Map.Strict (Map)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import JNI (Env, Object, Value (..))
import JNI qualified
import Network.HTTP.Client (Manager)
import System.FilePath ((</>))

import Chartta.Certificates (androids, certificatesIn, clientTrusting)
import Chartta.Downloads (Piece (..))
import Chartta.Fetch (Failure (..), Service, fetchPart)
import Chartta.Fetch qualified as Fetch
import Chartta.Sheets
    ( Held
    , Part
    , Sheet
    , deleteOld
    , deleteSuperseded
    , heldIn
    , newest
    , sheetName
    , sheetsUnder
    , startAnew
    )

data Fetcher = Fetcher
    { service :: Maybe Service
    , client :: IORef (Maybe Manager)
      -- ^ Once the first fetch has made it.
    , root :: FilePath
      -- ^ Under which the directories of sheets are.
    , thread :: IORef (Maybe ThreadId)
      -- ^ The last one begun. It ends the one before it first, so that no two
      -- write to the same files.
    }

-- | From this service, if there is one, into the newest directory under this
-- one.
fetcher :: Maybe Service -> FilePath -> IO Fetcher
fetcher service root = do
    client <- newIORef Nothing
    thread <- newIORef Nothing
    let its = Fetcher{service, client, root, thread}
    -- What the app left undone when it last ended, and what its map could still
    -- have been reading then.
    its <$ deleting its (deleteOld root >> deleteSuperseded root)

sheetsNow :: Fetcher -> IO (Map Sheet Held)
sheetsNow its = sheetsUnder its.root

-- | Fetches this piece, and nothing else any more. The main thread then hears
-- how many percent of it are here, and how it ended.
fetch :: Fetcher -> Piece -> (Env -> Int -> IO ()) -> (Env -> Either Failure Held -> IO ()) -> IO ()
fetch its piece came ended = asking its ended $ \manager service directory ->
    fetchPart
        manager
        service
        piece.sheet
        piece.part
        (directory </> Text.unpack (sheetName piece.sheet))
        (\percent -> onMain (\env -> came env percent))
        >>= either (pure . Left) (const (maybe (Left NotUnderstood) Right <$> heldIn directory piece.sheet))

-- | Asks what the service has of a sheet that the phone has, and does nothing
-- else any more. The main thread then hears that, and what is known of the
-- phone's.
askAbout :: Fetcher -> Sheet -> (Env -> Either Failure (Map Part Text, Held) -> IO ()) -> IO ()
askAbout its sheet learned = asking its learned $ \manager service directory ->
    Fetch.askAbout manager service sheet directory
        >>= either
            (pure . Left)
            (\hashes -> maybe (Left NotUnderstood) (Right . (hashes,)) <$> heldIn directory sheet)

-- | Asks something of the service, if there is one, in place of all else, given
-- the directory of sheets. The main thread then hears what came of it.
asking
    :: Fetcher
    -> (Env -> Either Failure a -> IO ())
    -> (Manager -> Service -> FilePath -> IO (Either Failure a))
    -> IO ()
asking its tell ask = case its.service of
    Nothing -> pure ()
    Just service -> do
        directory <- maybe (made its) pure =<< newest its.root
        instead its $ \unmask -> do
            outcome <-
                unmask . caught (pure (Left NoAnswer)) $ do
                    manager <- maybe (clientMade its) pure =<< readIORef its.client
                    ask manager service directory
            onMain (`tell` outcome)

-- | Whether Data Saver is on, and limits this app on the network that the phone
-- is on: it doesn't on one that isn't metered.
savingData :: Env -> Object -> IO Bool
savingData env context = do
    name <- JNI.string env "connectivity"
    manager <- JNI.call env context "getSystemService" "(Ljava/lang/String;)Ljava/lang/Object;" [L name] :: IO Object
    metered <- JNI.call env manager "isActiveNetworkMetered" "()Z" []
    status <- JNI.call env manager "getRestrictBackgroundStatus" "()I" [] :: IO Int32
    pure (metered && status == restrictBackgroundStatusEnabled)
    where
        restrictBackgroundStatusEnabled = 3

-- | Takes a while: Android has some 150 certificates, a file each.
clientMade :: Fetcher -> IO Manager
clientMade its = do
    certificates <- certificatesIn androids
    onMain $ \env ->
        note env ("sheets come by HTTPS with " <> Text.pack (show (length certificates)) <> " certificates")
    client <- clientTrusting certificates
    client <$ writeIORef its.client (Just client)

-- | Has the sheets that come from now on go to a new directory, and deletes
-- the others.
emptied :: Fetcher -> IO ()
emptied its = made its >> deleting its (deleteOld its.root)

made :: Fetcher -> IO FilePath
made its = startAnew its.root . floor . (* 1e6) =<< getPOSIXTime

-- | Does this deletion, and can't be ended before it is done.
deleting :: Fetcher -> IO () -> IO ()
deleting its deletion = instead its (\_ -> uninterruptibleMask_ (caught (pure ()) deletion))

-- | Does this on a thread of its own, once the one before it has ended. It can
-- be ended where it lets itself be, given what does.
instead :: Fetcher -> ((forall a. IO a -> IO a) -> IO ()) -> IO ()
instead its act = do
    before <- readIORef its.thread
    now <- mask_ (forkIOWithUnmask (\unmask -> uninterruptibleMask_ (traverse_ killThread before) >> act unmask))
    writeIORef its.thread (Just now)

-- | Does this, or on failing something else, with a line in the log.
caught :: IO a -> IO a -> IO a
caught otherwise' act =
    try act >>= \case
        Right done -> pure done
        Left failure
            | Just stopped <- fromException failure -> throwIO (stopped :: SomeAsyncException)
            | otherwise -> do
                onMain (\env -> note env ("sheets: " <> Text.pack (displayException (failure :: SomeException))))
                otherwise'

-- | Ends it, and returns once it has ended.
stop :: Fetcher -> IO ()
stop its = readIORef its.thread >>= traverse_ killThread
