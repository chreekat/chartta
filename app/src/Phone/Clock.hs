-- | The phone's clocks.
module Phone.Clock (sinceStart, clockNow) where

import Data.Int (Int32, Int64)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Clock (Clock (..))

-- | In seconds since the phone started, its sleep included.
sinceStart :: Env -> IO Double
sinceStart env = (/ 1e9) . fromIntegral <$> nanoseconds
    where
        nanoseconds = JNI.callStatic env "android/os/SystemClock" "elapsedRealtimeNanos" "()J" [] :: IO Int64

-- | The time of day where the phone is set to be.
clockNow :: Env -> IO Clock
clockNow env = do
    now <- JNI.callStatic env "java/lang/System" "currentTimeMillis" "()J" [] :: IO Int64
    zone <- JNI.callStatic env "java/util/TimeZone" "getDefault" "()Ljava/util/TimeZone;" [] :: IO Object
    ahead <- JNI.call env zone "getOffset" "(J)I" [J now] :: IO Int32
    pure Clock{time = fromIntegral now / 1000, ahead = fromIntegral ahead / 1000}
