-- | The thread that fetches sheets, one archive at a time, and what else is
-- done to their files.
module Phone.Sheets (Fetcher, fetcher, sheetsNow, fetch, emptied, stop) where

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
import Data.Map.Strict (Map)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import JNI (Env)
import Network.HTTP.Client (Manager)
import System.FilePath ((</>))

import Chartta.Certificates (androids, certificatesIn, clientTrusting)
import Chartta.Downloads (Piece (..))
import Chartta.Fetch (Failure (..), Service, fetchPart)
import Chartta.Sheets (Held, Sheet, deleteOld, heldIn, newest, sheetName, sheetsUnder, startAnew)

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
    -- What the app left undone when it last ended.
    its <$ deleting its

sheetsNow :: Fetcher -> IO (Map Sheet Held)
sheetsNow its = sheetsUnder its.root

-- | Fetches this piece, and nothing else any more. The main thread then hears
-- how many percent of it are here, and how it ended.
fetch :: Fetcher -> Piece -> (Env -> Int -> IO ()) -> (Env -> Either Failure Held -> IO ()) -> IO ()
fetch its piece came ended = case its.service of
    Nothing -> pure ()
    Just service -> do
        directory <- maybe (made its) pure =<< newest its.root
        instead its $ \unmask -> do
            outcome <-
                unmask . caught (pure (Left NoAnswer)) $ do
                    manager <- maybe (clientMade its) pure =<< readIORef its.client
                    fetchPart
                        manager
                        service
                        piece.sheet
                        piece.part
                        (directory </> Text.unpack (sheetName piece.sheet))
                        (\percent -> onMain (\env -> came env percent))
                        >>= either
                            (pure . Left)
                            (const (maybe (Left NotUnderstood) Right <$> heldIn directory piece.sheet))
            onMain (`ended` outcome)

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
emptied its = made its >> deleting its

made :: Fetcher -> IO FilePath
made its = startAnew its.root . floor . (* 1e6) =<< getPOSIXTime

-- | Deletes all sheets but those of the newest directory, and can't be ended
-- before that is done.
deleting :: Fetcher -> IO ()
deleting its = instead its (\_ -> uninterruptibleMask_ (caught (pure ()) (deleteOld its.root)))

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
