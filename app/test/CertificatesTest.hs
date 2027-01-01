module CertificatesTest (tests) where

import Control.Exception (bracket)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.IO qualified as Text
import System.Directory (createDirectory, getTemporaryDirectory, removeFile, removePathForcibly)
import System.FilePath ((</>))
import System.IO (hClose, openTempFile)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

import Chartta.Certificates

tests :: TestTree
tests =
    testGroup
        "Certificates"
        [ testCase "Android's are read by their names, whatever else is there, from the first directory with any" $
            bracket temporary removePathForcibly $ \directory -> do
                Text.writeFile (directory </> "00673b5b.0") certificate
                Text.writeFile (directory </> "01419da9.0") certificate
                Text.writeFile (directory </> "README") "none"
                let found directories = length <$> certificatesIn directories
                found [directory] >>= (@?= 2)
                found [directory </> "nowhere", directory] >>= (@?= 2)
                found [directory </> "nowhere"] >>= (@?= 0)
        ]
    where
        temporary = do
            (path, handle) <- (`openTempFile` "certificates") =<< getTemporaryDirectory
            hClose handle
            removeFile path
            path <$ createDirectory path

certificate :: Text
certificate =
    Text.unlines
        ( [ "-----BEGIN CERTIFICATE-----"
          , "MIIBhTCCASugAwIBAgIUL5U1qNhsqIqE8XaSbZvm0ZYhBS4wCgYIKoZIzj0EAwIw"
          , "FzEVMBMGA1UEAwwMY2hhcnR0YSB0ZXN0MCAXDTI2MTIzMTE0MjIzNVoYDzIxMjYx"
          , "MjA3MTQyMjM1WjAXMRUwEwYDVQQDDAxjaGFydHRhIHRlc3QwWTATBgcqhkjOPQIB"
          , "BggqhkjOPQMBBwNCAASo2UFqJxaif0Q/WHQGQWfXgTRfJXYG/9C4upmcDVvLs0SS"
          , "Kk0r+QwgRMTfzYtF1AWuYpYVKtJEiRU+gjUqhKblo1MwUTAdBgNVHQ4EFgQU+iqM"
          , "8Ko1+n1LbB51YPQxwNE2leUwHwYDVR0jBBgwFoAU+iqM8Ko1+n1LbB51YPQxwNE2"
          , "leUwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNIADBFAiEAvpsVXQ2m7kcT"
          , "gOJfdKvJGJrlQSJWzc6XWTmCBPP9ku8CIAW8hsfcO4Kl1fdRFDtEdGRT7z8vLdx2"
          , "tgYVfTm3yanq"
          , "-----END CERTIFICATE-----"
          ]
        )
