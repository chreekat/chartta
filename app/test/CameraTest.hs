module CameraTest (tests, AnyCamera (..), AnyPoint (..), pixel) where

import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Arbitrary (..), Property, choose, counterexample, testProperty, (===))

import Chartta.Camera

newtype AnyCamera = AnyCamera Camera
    deriving (Show)

-- | Away from the poles, where a camera is moved to keep them out of sight.
instance Arbitrary AnyCamera where
    arbitrary = do
        lat <- choose (-70, 70)
        lon <- choose (-180, 180)
        zoom <- choose (4, 18)
        bearing <- choose (0, 360)
        pure (AnyCamera Camera{center = Place{lat, lon}, zoom, bearing})
    shrink (AnyCamera camera) =
        AnyCamera
            <$> [camera{bearing = 0} | camera.bearing /= 0]
                <> [camera{zoom = 10} | camera.zoom /= 10]
                <> [camera{center = Place{lat = 0, lon = 0}} | camera.center /= Place{lat = 0, lon = 0}]

newtype AnyPoint = AnyPoint Point
    deriving (Show)

instance Arbitrary AnyPoint where
    arbitrary = (\x y -> AnyPoint Point{x, y}) <$> choose (0, 412) <*> choose (0, 800)
    shrink (AnyPoint at) = [AnyPoint Point{x, y} | (x, y) <- shrink (at.x, at.y), x >= 0, y >= 0]

display :: Size
display = Size{width = 412, height = 800}

-- | Where a place is on the display, by the textbook's Mercator.
pixel :: Size -> Camera -> Place -> Point
pixel size camera place =
    Point{x = size.width / 2 + dx * cos b + dy * sin b, y = size.height / 2 - dx * sin b + dy * cos b}
    where
        b = camera.bearing * pi / 180
        wide = 512 * 2 ** camera.zoom
        dx = wide * around ((place.lon - camera.center.lon) / 360)
        dy = wide * (north camera.center - north place) / (2 * pi)
        north at = log (tan (pi / 4 + at.lat * pi / 360))
        around turns = turns - fromIntegral (round turns :: Int)

close :: Point -> Point -> Property
close a b = counterexample (show a <> " is not " <> show b) (abs (a.x - b.x) < 0.01 && abs (a.y - b.y) < 0.01)

tests :: TestTree
tests =
    testGroup
        "Camera"
        [ testProperty "a pan takes the center where the fingers went" $ \(AnyCamera camera) (AnyPoint way) ->
            pixel display (pan display way camera) camera.center
                `close` Point{x = display.width / 2 + way.x, y = display.height / 2 + way.y}
        , testProperty "a pinch and twist scale and turn the map about the fingers"
            $ \(AnyCamera camera) (AnyPoint from) (AnyPoint to) ->
                let spread = 1.5
                    turned = 20
                    after = follow display Grip{middle = from, apart = 100} Grip{middle = to, apart = 100 * spread} turned camera
                    -- The way from the fingers to the center, scaled and turned.
                    x = (display.width / 2 - from.x) * spread
                    y = (display.height / 2 - from.y) * spread
                    a = turned * pi / 180
                 in pixel display after camera.center
                        `close` Point{x = to.x + x * cos a - y * sin a, y = to.y + x * sin a + y * cos a}
        , testProperty "a place is where the camera shows it" $ \(AnyCamera camera) (AnyCamera other) ->
            onDisplay display camera other.center `close` pixel display camera other.center
        , testProperty "what a point of the display shows is there" $ \(AnyCamera camera) (AnyPoint at) ->
            pixel display camera (placeAt display camera at) `close` at
        , testCase "a twist turns the display's top the other way" $
            (follow display (Grip middle 100) (Grip middle 100) 30 beginning).bearing @?= 330
        , testProperty "zooming keeps the center" $ \(AnyCamera camera) -> (zoomBy display 1 camera).center === camera.center
        , testCase "nothing beyond the poles shows" $ do
            let far = pan display Point{x = 0, y = 1e6} beginning{zoom = 3}
            round (pixel display far Place{lat = 85.0511287798, lon = 24.1}).y @?= (0 :: Int)
            (within display beginning{zoom = 0}).zoom @?= logBase 2 (800 / 512)
        , testCase "zoom 14 at the equator has 9.55 m in a dp of half a tile" $
            round (100 * metersPerDp beginning{center = Place{lat = 0, lon = 0}, zoom = 13}) @?= (955 :: Int)
        ]
    where
        middle = Point{x = 206, y = 400}
