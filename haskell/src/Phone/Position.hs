-- | Following the phone's position, from one source at a time, in a service
-- that goes on out of sight: Following.java.
module Phone.Position (Follower, isFollower, allowed, ask, start, follow, unfollow, heard, sinceStart) where

import Data.Foldable (traverse_)
import Data.Int (Int32, Int64)
import Data.Text (Text)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Camera (Place (..))
import Chartta.Tracking (Fix (..), Report (..), Trouble (..))

-- | The service, and what Android tells positions to.
data Follower = Follower{service, listener :: Object}

isFollower :: Env -> Object -> IO Bool
isFollower env component = JNI.instanceOf env component "net/chreekat/chartta/haskell/Following"

fine, coarse :: Text
fine = "android.permission.ACCESS_FINE_LOCATION"
coarse = "android.permission.ACCESS_COARSE_LOCATION"

-- | Whether the app may know the position, be it a rough one.
allowed :: Env -> Object -> IO Bool
allowed env context = or <$> traverse granted [fine, coarse]
    where
        granted permission = do
            name <- JNI.string env permission
            (== (0 :: Int32)) <$> JNI.call env context "checkSelfPermission" "(Ljava/lang/String;)I" [L name]

-- | Has Android ask the user, over this activity, which has the user's
-- attention again afterwards. The last is for the notification that shows
-- while the position is followed.
ask :: Env -> Object -> IO ()
ask env activity = do
    names <- traverse (JNI.string env) [fine, coarse, "android.permission.POST_NOTIFICATIONS"]
    names' <- JNI.array env "java/lang/String" names
    JNI.run env activity "requestPermissions" "([Ljava/lang/String;I)V" [L names', I 0]

-- | Has the service begin, if it hasn't, which the app then hears of.
start :: Env -> Object -> IO ()
start env context = do
    name <- JNI.string env "net.chreekat.chartta.haskell.Following"
    intent <- JNI.new env "android/content/Intent" "()V" []
    JNI.run
        env
        intent
        "setClassName"
        "(Landroid/content/Context;Ljava/lang/String;)Landroid/content/Intent;"
        [L context, L name]
    JNI.run
        env
        context
        "startForegroundService"
        "(Landroid/content/Intent;)Landroid/content/ComponentName;"
        [L intent]

-- | Has Android tell a position each second, given the service that has just
-- begun, and says how that starts out.
follow :: Env -> Object -> IO (Follower, Report)
follow env this = do
    service <- JNI.keep env this
    listener <-
        JNI.keep env =<< JNI.new env "net/chreekat/chartta/haskell/Positions" "(Landroid/content/Context;)V" [L this]
    on <- JNI.call env listener "begin" "()Z" []
    report <- if on then Following <$> sinceStart env else pure (Unavailable Off)
    pure (Follower{service, listener}, report)

unfollow :: Env -> Follower -> IO ()
unfollow env follower = do
    JNI.run env follower.listener "end" "()V" []
    traverse_ (JNI.release env) [follower.listener, follower.service]

-- | What Positions.java told, by its number, if that is one of its own.
heard :: Env -> Int32 -> Object -> IO (Maybe Report)
heard env number told = case number of
    20 -> do
        lat <- JNI.call env told "getLatitude" "()D" []
        lon <- JNI.call env told "getLongitude" "()D" []
        known <- JNI.call env told "hasAccuracy" "()Z" []
        accuracy <- JNI.call env told "getAccuracy" "()F" [] :: IO Float
        at <- seconds <$> JNI.call env told "getElapsedRealtimeNanos" "()J" []
        pure
            ( Just
                ( Fixed
                    Fix{place = Place{lat, lon}, accuracy = if known then Just (realToFrac accuracy) else Nothing, at}
                )
            )
    21 -> Just . Following <$> sinceStart env
    22 -> pure (Just (Unavailable Off))
    _ -> pure Nothing

-- | In seconds, the phone's sleep included.
sinceStart :: Env -> IO Double
sinceStart env = seconds <$> JNI.callStatic env "android/os/SystemClock" "elapsedRealtimeNanos" "()J" []

seconds :: Int64 -> Double
seconds nanoseconds = fromIntegral nanoseconds / 1e9
