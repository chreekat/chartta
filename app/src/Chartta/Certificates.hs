-- | Whom to trust on the Internet, as Android has it.
module Chartta.Certificates (androids, certificatesIn, clientTrusting) where

import Control.Exception (IOException, handle)
import Data.Default (def)
import Data.X509 (SignedCertificate)
import Data.X509.CertificateStore (makeCertificateStore, readCertificates)
import Network.Connection.Internal (ConnectionContext (..))
import Network.HTTP.Client (Manager)
import Network.HTTP.Client.TLS (mkManagerSettingsContext, newTlsManagerWith)
import System.Directory (listDirectory)
import System.FilePath ((</>))

-- | Where Android keeps the certificates that it trusts: from 14 on, and
-- before that.
androids :: [FilePath]
androids = ["/apex/com.android.conscrypt/cacerts", "/system/etc/security/cacerts"]

-- | Those in the files of the first of these directories that has any. The TLS
-- library's own search skips files with names like Android's, @00673b5b.0@.
certificatesIn :: [FilePath] -> IO [SignedCertificate]
certificatesIn [] = pure []
certificatesIn (directory : others) = do
    names <- orNone (listDirectory directory)
    found <- concat <$> traverse (orNone . readCertificates . (directory </>)) names
    if null found then certificatesIn others else pure found
    where
        orNone = handle (\(_ :: IOException) -> pure [])

-- | An HTTP client that trusts whom these certificates vouch for, and no other.
clientTrusting :: [SignedCertificate] -> IO Manager
clientTrusting certificates =
    newTlsManagerWith
        ( mkManagerSettingsContext
            (Just ConnectionContext{globalCertificateStore = makeCertificateStore certificates})
            def
            Nothing
        )
