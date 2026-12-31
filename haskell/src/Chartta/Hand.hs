-- | What fingers on the map do to it: a pan that glides on after a swipe, a
-- pinch that scales, and a twist that turns it.
module Chartta.Hand
    ( Touch (..)
    , Change (..)
    , touchFrom
    , Hold
    , Glide (..)
    , grab
    , drag
    , wheel
    , speedOf
    , glideOn
    , glideOf
    , reach
    , Latch (..)
    , latchOn
    )
where

import Data.Fixed (mod')
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map

import Chartta.Camera (Camera (..), Grip (..), Point (..), Size (..), follow, zoomBy)
import Chartta.Mode (Orientation (..))

-- | An event of the touchscreen. Times are in seconds, on one clock.
data Touch = Touch
    { time :: Double
    , change :: Change
    , fingers :: Map Int Point
      -- ^ Where each finger is, one that lifts included.
    }
    deriving (Eq, Show)

data Change
    = Landed Int
    | Moved
    | Lifted Int
    | -- | Android took the touch away: nothing is to come of it.
      Cancelled
    deriving (Eq, Show)

-- | An event as Overlay.java tells of it: Android's number for what
-- happened, the id of the finger it happened to, when, and then each
-- finger's id and place.
touchFrom :: [Double] -> Maybe Touch
touchFrom = \case
    number : finger : time : rest -> do
        change <- case round number :: Int of
            0 -> Just (Landed (round finger))
            5 -> Just (Landed (round finger))
            1 -> Just (Lifted (round finger))
            6 -> Just (Lifted (round finger))
            2 -> Just Moved
            3 -> Just Cancelled
            _ -> Nothing
        fingers <- places rest
        Just Touch{time, change, fingers = Map.fromList fingers}
    _ -> Nothing
    where
        places = \case
            finger : x : y : rest -> ((round finger, Point{x, y}) :) <$> places rest
            [] -> Just []
            _ -> Nothing

-- | The fingers on the map.
data Hold = Hold
    { fingers :: Map Int Point
    , trail :: [(Double, Point)]
      -- ^ When a lone finger was where, the last first; none once there were two.
    , twist :: Twist
    }
    deriving (Eq, Show)

-- | How far two fingers have turned since they landed.
data Twist
    = -- | By these degrees, too few to say that they mean to.
      Slight Double
    | Turning
    deriving (Eq, Show)

-- | A swipe going on, its speed in dp a second as it was then.
data Glide = Glide{since :: Double, speed :: Point}
    deriving (Eq, Show)

-- | The first finger is on the map.
grab :: Touch -> Hold
grab touch =
    Hold{fingers = touch.fingers, trail = [(touch.time, at) | [at] <- [Map.elems touch.fingers]], twist = Slight 0}

-- | What a touch does to the map: how it is held then, or how it glides on
-- once let go, if at all.
drag :: Size -> Orientation -> Touch -> Hold -> Camera -> (Either (Maybe Glide) Hold, Camera)
drag size orientation touch hold camera = case touch.change of
    Landed _ -> (Right (grab touch){trail = []}, camera)
    Moved -> (Right moved, camera')
    Lifted finger
        | Map.null left -> (Left (glide <$> speedOf touch.time hold.trail), camera')
        | otherwise -> (Right Hold{fingers = left, trail = [], twist = Slight 0}, camera')
        where
            left = Map.delete finger touch.fingers
    Cancelled -> (Left Nothing, camera)
    where
        moved =
            Hold
                { fingers = touch.fingers
                , trail = [(touch.time, at) | not (null hold.trail), [at] <- [Map.elems touch.fingers]] <> recent
                , twist
                }
        recent = takeWhile (\(at, _) -> touch.time - at <= window) hold.trail
        camera'
            | touch.fingers == hold.fingers = camera
            | otherwise = follow size (grip hold.fingers) (grip touch.fingers) turned camera
        (twist, turned) = case (orientation, hold.twist) of
            (NorthUp, _) -> (Slight 0, 0)
            (Free, Turning) -> (Turning, by)
            -- The turn until then is dropped, so that the map doesn't jump.
            (Free, Slight sofar) | abs (sofar + by) >= 15 -> (Turning, 0)
            (Free, Slight sofar) -> (Slight (sofar + by), 0)
        by = turn (Map.elems hold.fingers) (Map.elems touch.fingers)
        glide speed = Glide{since = touch.time, speed}

-- | What a touch does to a map that keeps its center, and so can't be
-- dragged: one finger turns it, if it may turn, by the angle that it sweeps
-- around the center, and two scale it. Nothing glides on.
wheel :: Size -> Orientation -> Touch -> Hold -> Camera -> (Either (Maybe Glide) Hold, Camera)
wheel size orientation touch hold camera = case touch.change of
    Moved -> (Right (holding touch.fingers), camera')
    Lifted finger
        | Map.null left -> (Left Nothing, camera')
        | otherwise -> (Right (holding left), camera')
        where
            left = Map.delete finger touch.fingers
    Landed _ -> (Right (holding touch.fingers), camera)
    Cancelled -> (Left Nothing, camera)
    where
        holding fingers = Hold{fingers, trail = [], twist = Slight 0}
        camera' = case (Map.elems hold.fingers, Map.elems touch.fingers) of
            ([from], [to])
                | orientation == Free ->
                    camera{bearing = (camera.bearing - turn [middle, from] [middle, to]) `mod'` 360}
            (_ : _ : _, _ : _ : _)
                | min before after > 1 -> zoomBy size (logBase 2 (after / before)) camera
            _ -> camera
        before = (grip hold.fingers).apart
        after = (grip touch.fingers).apart
        middle = Point{x = size.width / 2, y = size.height / 2}

grip :: Map Int Point -> Grip
grip fingers = Grip{middle, apart = mean [sqrt ((at.x - middle.x) ^ two + (at.y - middle.y) ^ two) | at <- places]}
    where
        places = Map.elems fingers
        middle = Point{x = mean ((.x) <$> places), y = mean ((.y) <$> places)}
        mean values = sum values / fromIntegral (max 1 (length values))
        two = 2 :: Int

-- | How far the first two fingers turned, in degrees clockwise.
turn :: [Point] -> [Point] -> Double
turn (a : b : _) (a' : b' : _) = degrees - 360 * fromIntegral (round (degrees / 360) :: Int)
    where
        degrees = (angle a' b' - angle a b) * 180 / pi
        angle from to = atan2 (to.y - from.y) (to.x - from.x)
turn _ _ = 0

-- | How long before it lifts a finger's speed is told from, in seconds.
window :: Double
window = 0.1

-- | The speed of a finger that lifts at this time, from its trail; none if it
-- was too slow or had stopped.
speedOf :: Double -> [(Double, Point)] -> Maybe Point
speedOf lifted trail = case takeWhile (\(at, _) -> lifted - at <= window) trail of
    -- Android says nothing while a finger is still.
    (late, to) : earlier@(_ : _)
        | lifted - late <= 0.04
        , (early, from) <- last earlier
        , late > early
        , speed <- Point{x = (to.x - from.x) / (late - early), y = (to.y - from.y) / (late - early)}
        , sqrt (speed.x * speed.x + speed.y * speed.y) >= 50 ->
            Just speed
    _ -> Nothing

-- | How far a swipe takes what it moves until this time, and how it goes on.
-- It slows as in the Flutter app, measured on the Pixel 6a: by e every 0.2 s,
-- from 2,580 dp/s some 510 dp in 1.1 s.
glideOn :: Double -> Glide -> (Point, Maybe Glide)
glideOn now glide = (Point{x = way glide.speed.x speed.x, y = way glide.speed.y speed.y}, next)
    where
        kept = exp (-(rate * max 0 (now - glide.since)))
        speed = Point{x = glide.speed.x * kept, y = glide.speed.y * kept}
        way before after = (before - after) / rate
        next
            | sqrt (speed.x * speed.x + speed.y * speed.y) < 10 = Nothing
            | otherwise = Just Glide{since = max now glide.since, speed}

-- | How fast a glide slows: by e in this part of a second.
rate :: Double
rate = 5

-- | The glide from this time on that ends so far away.
glideOf :: Double -> Point -> Glide
glideOf since way = Glide{since, speed = Point{x = rate * way.x, y = rate * way.y}}

-- | How far it goes in all.
reach :: Glide -> Point
reach glide = Point{x = glide.speed.x / rate, y = glide.speed.y / rate}

-- | What a list does once a glide has brought it to a row: a spring pulls it
-- there. It is so many dp past it, at so many dp/s.
data Latch = Latch{since, past, speed :: Double}
    deriving (Eq, Show)

-- | How far past its row a list is at this time, and how it goes on: over the
-- row and back if it came in fast, as in the Flutter app.
latchOn :: Double -> Latch -> (Double, Maybe Latch)
latchOn now latch
    | abs past < 0.3 && abs speed < 3 = (0, Nothing)
    | otherwise = (past, Just Latch{since = max now latch.since, past, speed})
    where
        time = max 0 (now - latch.since)
        stiffness = 600
        damping = 0.4 * sqrt stiffness
        turning = sqrt (stiffness - damping * damping)
        kept = exp (-(damping * time))
        swing = (latch.speed + damping * latch.past) / turning
        past = kept * (latch.past * cos (turning * time) + swing * sin (turning * time))
        speed =
            kept
                * ( latch.speed * cos (turning * time)
                        - (latch.past * turning + damping * swing) * sin (turning * time)
                  )
