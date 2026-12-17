{-# LANGUAGE ForeignFunctionInterface #-}

-- | The core as a shell calls it, over the C ABI.
module Chartta.Foreign
    ( dispatch
    ) where

import Chartta.Screen (view)
import Chartta.Session (Session, advance, open)
import Chartta.Session qualified as Session
import Chartta.Wire (effectValue, eventFrom)
import Control.Concurrent.MVar (MVar, modifyMVar, newMVar)
import Control.Exception (SomeException, displayException, try)
import Data.Aeson (Value (..), decodeStrict, encode, object, (.=))
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as Lazy
import Data.ByteString.Unsafe (unsafeUseAsCStringLen)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (getCurrentTime, minutesToTimeZone)
import Foreign.C.Types (CChar, CInt (..))
import Foreign.Marshal.Alloc (mallocBytes)
import Foreign.Marshal.Utils (copyBytes)
import Foreign.Ptr (Ptr)
import Foreign.Storable (poke)
import System.IO.Unsafe (unsafePerformIO)

-- | The one app this process runs, once started.
running :: MVar (Maybe Session)
running = unsafePerformIO (newMVar Nothing)
{-# NOINLINE running #-}

-- | Answers a shell's message: @{"start": {"store": path, "archive": path}}@ opens the app; @{"zone": minutes
-- east of UTC, "event": event}@ gives it an event. The answer holds the screen to draw and the effects to
-- perform, or an error.
dispatch :: ByteString -> IO ByteString
dispatch message = do
    answer <- try $ modifyMVar running $ \session -> case (decodeStrict message, session) of
        (Just (Object members), _)
            | Just (Object start) <- KeyMap.lookup "start" members
            , Just (String store) <- KeyMap.lookup "store" start
            , Just (String archive) <- KeyMap.lookup "archive" start -> do
                opened <- open (Text.unpack store) archive
                pure (Just opened, object ["started" .= True])
        (Just (Object members), Just current)
            | Just (Number zone) <- KeyMap.lookup "zone" members
            , Just event <- eventFrom =<< KeyMap.lookup "event" members -> do
                now <- getCurrentTime
                (next, effects) <- advance now event current
                pure
                    ( Just next
                    , object
                        [ "screen" .= view (minutesToTimeZone (round zone)) now next.model
                        , "effects" .= map effectValue effects
                        ]
                    )
        (_, Nothing) -> pure (session, failure "not started")
        _ -> pure (session, failure "not understood")
    pure . Lazy.toStrict . encode $ case answer of
        Right value -> value
        Left exception -> failure (Text.pack (displayException (exception :: SomeException)))
  where
    failure :: Text -> Value
    failure reason = object ["error" .= reason]

-- | 'dispatch' for C: the answer is the caller's to free.
dispatchC :: Ptr CChar -> CInt -> Ptr CInt -> IO (Ptr CChar)
dispatchC message size answerSize = do
    answer <- dispatch =<< ByteString.packCStringLen (message, fromIntegral size)
    unsafeUseAsCStringLen answer $ \(bytes, count) -> do
        copy <- mallocBytes (max 1 count)
        copyBytes copy bytes count
        poke answerSize (fromIntegral count)
        pure copy

foreign export ccall "chartta_dispatch" dispatchC :: Ptr CChar -> CInt -> Ptr CInt -> IO (Ptr CChar)
