-- | Where the map is looked at from, and how it moves under the fingers, in
-- Web Mercator as MapLibre lays it out. Lengths on the display are in dp.
module Chartta.Camera
    ( Place (..)
    , Point (..)
    , Size (..)
    , Camera (..)
    , Grip (..)
    , View (..)
    , World (..)
    , worldOf
    , placeOf
    , worldWidth
    , beginning
    , within
    , pan
    , zoomBy
    , follow
    , centerOn
    , faceNorth
    , metersPerDp
    , viewOf
    , onDisplay
    , placeAt
    )
where

import Data.Fixed (mod')

-- | WGS 84 degrees, north and east positive.
data Place = Place{lat, lon :: Double}
    deriving (Eq, Ord, Show)

-- | On the display, from its top left corner, y down; or a way across it.
data Point = Point{x, y :: Double}
    deriving (Eq, Show)

data Size = Size{width, height :: Double}
    deriving (Eq, Show)

data Camera = Camera
    { center :: Place
    , zoom :: Double
      -- ^ The world is 512 dp wide at 0, and twice that with each level.
    , bearing :: Double
      -- ^ Which way the display's top faces, in degrees clockwise from north.
    }
    deriving (Eq, Show)

-- | How the fingers hold the map.
data Grip = Grip
    { middle :: Point
    , apart :: Double
      -- ^ How far the fingers are from their middle; 0 for one finger.
    }
    deriving (Eq, Show)

-- | Pallastunturi, the middle of the first test area.
beginning :: Camera
beginning = Camera{center = Place{lat = 68, lon = 24.1}, zoom = 10, bearing = 0}

-- | A place on the world's square, 1 wide and high, y down from the north.
data World = World Double Double

worldOf :: Place -> World
worldOf place = World ((place.lon + 180) / 360) ((1 - log (tan phi + 1 / cos phi) / pi) / 2)
    where
        phi = place.lat * pi / 180

placeOf :: World -> Place
placeOf (World x y) =
    Place{lat = atan (sinh (pi * (1 - 2 * y))) * 180 / pi, lon = (x `mod'` 1) * 360 - 180}

-- | How many dp wide the world is.
worldWidth :: Double -> Double
worldWidth zoom = 512 * 2 ** zoom

-- | What a way across the display is on the world's square.
onWorld :: Camera -> Point -> World
onWorld camera way = World ((way.x * cos b - way.y * sin b) / wide) ((way.x * sin b + way.y * cos b) / wide)
    where
        b = camera.bearing * pi / 180
        wide = worldWidth camera.zoom

-- | The nearest camera that a display of this size can have: it shows
-- nothing north or south of the world, which MapLibre would not either.
within :: Size -> Camera -> Camera
within size camera = camera{center = center, zoom = zoom}
    where
        zoom = max (logBase 2 (max 1 size.height / 512)) (min 25 (max 0 camera.zoom))
        edge = size.height / 2 / worldWidth zoom
        World x y = worldOf camera.center
        center
            | y < edge || y > 1 - edge = placeOf (World x (max edge (min (1 - edge) y)))
            | otherwise = camera.center

-- | Moves the map this way across the display.
pan :: Size -> Point -> Camera -> Camera
pan size way camera = within size camera{center = placeOf (World (x - dx) (y - dy))}
    where
        World x y = worldOf camera.center
        World dx dy = onWorld camera way

-- | Closer by these levels, or further when negative, about the center.
zoomBy :: Size -> Double -> Camera -> Camera
zoomBy size levels camera = within size camera{zoom = camera.zoom + levels}

-- | Has the places under the fingers stay under them as they go from one
-- grip to another, having turned clockwise by these degrees.
follow :: Size -> Grip -> Grip -> Double -> Camera -> Camera
follow size from to turned camera = within size turnedTo{center = placeOf (World (x + fx - tx) (y + fy - ty))}
    where
        -- Too close together to tell how far they spread.
        scale = if min from.apart to.apart > 1 then to.apart / from.apart else 1
        Camera{zoom} = within size camera{zoom = camera.zoom + logBase 2 scale}
        turnedTo = camera{zoom, bearing = (camera.bearing - turned) `mod'` 360}
        World x y = worldOf camera.center
        World fx fy = onWorld camera (fromCenter from)
        World tx ty = onWorld turnedTo (fromCenter to)
        fromCenter grip = Point{x = grip.middle.x - size.width / 2, y = grip.middle.y - size.height / 2}

-- | The same map with its center elsewhere.
centerOn :: Size -> Place -> Camera -> Camera
centerOn size place camera = within size camera{center = place}

-- | What the display shows, on the world's square: 1 wide and high, y down
-- from the north. It can reach past the antimeridian.
data View = View
    { x, y :: Double
      -- ^ Its center.
    , wide, high :: Double
      -- ^ How far it reaches from there to either side, and up and down.
    }
    deriving (Eq, Show)

viewOf :: Size -> Camera -> View
viewOf size camera = View{x, y, wide = max (abs ax) (abs bx), high = max (abs ay) (abs by)}
    where
        World x y = worldOf camera.center
        World ax ay = onWorld camera Point{x = size.width / 2, y = size.height / 2}
        World bx by = onWorld camera Point{x = size.width / 2, y = -(size.height / 2)}

-- | Where on a display of this size a place is, by the nearest way around the
-- world.
onDisplay :: Size -> Camera -> Place -> Point
onDisplay size camera place =
    Point{x = size.width / 2 + wide * (dx * cos b + dy * sin b), y = size.height / 2 + wide * (dy * cos b - dx * sin b)}
    where
        World cx cy = worldOf camera.center
        World px py = worldOf place
        dx = px - cx - fromIntegral (round (px - cx) :: Int)
        dy = py - cy
        b = camera.bearing * pi / 180
        wide = worldWidth camera.zoom

-- | What place a point of a display of this size shows.
placeAt :: Size -> Camera -> Point -> Place
placeAt size camera at = placeOf (World (x + dx) (y + dy))
    where
        World x y = worldOf camera.center
        World dx dy = onWorld camera Point{x = at.x - size.width / 2, y = at.y - size.height / 2}

faceNorth :: Camera -> Camera
faceNorth camera = camera{bearing = 0}

-- | The map's scale at the display's center.
metersPerDp :: Camera -> Double
metersPerDp camera = 2 * pi * 6378137 * cos (camera.center.lat * pi / 180) / worldWidth camera.zoom
