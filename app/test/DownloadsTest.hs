module DownloadsTest (tests) where

import Data.List (sort)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (counterexample, testProperty, (===), (==>))

import CameraTest (AnyCamera (..))
import Chartta.Archive (Kind (..))
import Chartta.Camera
import Chartta.Downloads
import Chartta.Fetch (Failure (..))
import Chartta.Sheets (Held (..), Origin (..), Part (..), Sheet (..))

world, coarse, fine, beside :: Sheet
world = Sheet{zoom = 0, column = 0, row = 0}
coarse = Sheet{zoom = 6, column = 36, row = 15}
fine = Sheet{zoom = 9, column = 290, row = 122}
beside = Sheet{zoom = 9, column = 291, row = 122}

phone :: Size
phone = Size{width = 411, height = 866}

at :: Double -> Double -> Double -> Camera
at lat lon zoom = Camera{center = Place{lat, lon}, zoom, bearing = 0}

needs :: [Sheet] -> Needed
needs sheets = Needed{center = [], all = sheets}

-- | What is asked for at a time, having the next come, or fail, each time.
data Phone = Phone
    { now :: Double
    , held :: Map Sheet Held
    , downloads :: Downloads
    }

empty :: Phone
empty = Phone{now = 0, held = Map.empty, downloads = noDownloads}

wanting :: Needed -> Phone -> Phone
wanting needed phone' = phone'{downloads = want phone'.now phone'.held needed phone'.downloads}

arrives :: Kind -> Phone -> Phone
arrives kind phone' = case phone'.downloads.coming of
    Nothing -> phone'
    Just coming ->
        phone'
            { downloads = ended phone'.now Nothing phone'.downloads
            , held = Map.alter (Just . with coming.piece.part) coming.piece.sheet phone'.held
            }
    where
        with part before =
            let there =
                    maybe
                        Held{map = "map", kind, contours = Nothing, elevation = Nothing, origins = Map.empty}
                        id
                        before
             in case part of
                    MapPart -> there
                    ContoursPart -> there{contours = Just "contours"}
                    ElevationPart -> there{elevation = Just "elevation"}

fails :: Failure -> Phone -> Phone
fails why phone' = phone'{downloads = ended phone'.now (Just why) phone'.downloads}

later :: Double -> Phone -> Phone
later seconds phone' = phone'{now = phone'.now + seconds}

asked :: Phone -> Maybe Piece
asked phone' = (.piece) <$> phone'.downloads.coming

-- | All that is asked for while each arrives, until the phone lacks nothing.
order :: Kind -> Needed -> Phone -> [Piece]
order kind needed phone' = case next.downloads.coming of
    Just Coming{need = Lacking, piece} -> piece : order kind needed (arrives kind next)
    _ -> []
    where
        next = wanting needed phone'

tests :: TestTree
tests =
    testGroup
        "Downloads"
        [ testCase "each grid is needed from its own zoom on, the sheets at the center first" $ do
            (neededBy phone (at 68 24.1 5.9)).all @?= [world]
            (neededBy phone (at 68 24.1 6)).center @?= [world, coarse]
            (neededBy phone (at 68 24.1 9)).center @?= [world, coarse, fine]
            take 3 (neededBy phone (at 68 24.1 9)).all @?= [world, coarse, fine]
            let columns = [sheet.column | sheet <- (neededBy phone{width = 1100} (at 68 24.1 9)).all, sheet.zoom == 9]
            (minimum columns, maximum columns) @?= (289, 291)
        , testCase "a display across the antimeridian needs the sheets on both sides" $
            sort [sheet.column | sheet <- (neededBy phone{height = 100} (at (-17) 179.95 9)).all, sheet.zoom == 9]
                @?= [0, 511]
        , testCase "a display that isn't laid out yet needs nothing" $
            (neededBy Size{width = 0, height = 0} (at 68 24.1 9)).all @?= []
        , testProperty "whatever the display shows, what it needs is on the grids, and each once"
            $ \(AnyCamera camera) ->
                let needed = (neededBy phone (within phone camera)).all
                    onGrid sheet = all (\n -> n >= 0 && n < 2 ^ sheet.zoom) [sheet.column, sheet.row]
                 in counterexample (show needed) $
                        (filter (not . onGrid) needed, Map.size (Map.fromList [(sheet, ()) | sheet <- needed]))
                            === ([], length needed)
        , testProperty "turning the map needs no other sheets at the center" $ \(AnyCamera camera) ->
            camera.zoom >= 9 ==>
                (neededBy phone camera).center === (neededBy phone camera{bearing = 0}).center
        , testCase "every map comes before any contours, the finest first, and those before the elevations" $
            order Vector (needs [world, coarse, fine]) empty
                @?= (Piece <$> [world, coarse, fine] <*> [MapPart])
                    <> (Piece <$> [fine, coarse, world] <*> [ContoursPart])
                    <> [Piece fine ElevationPart]
        , testCase "a raster map wants no contours" $
            order Raster (needs [fine]) empty @?= [Piece fine MapPart, Piece fine ElevationPart]
        , testCase "an interrupted fetch goes on at once, and is no trouble" $ do
            let again = wanting (needs [fine]) (fails Interrupted (wanting (needs [fine]) empty))
            asked again @?= Just (Piece fine MapPart)
            trouble again.held Needed{center = [fine], all = [fine]} again.downloads @?= Nothing
        , testCase "trouble is over, and how much is here known, once some of a sheet comes" $
            for2 [NoAnswer, NotServed] $ \why -> do
                let needed = Needed{center = [fine], all = [fine]}
                    failed = fails why (wanting needed empty)
                    again = wanting needed (later 600 failed)
                    some = comes 42 again.downloads
                trouble Map.empty needed failed.downloads @?= Just why
                trouble Map.empty needed again.downloads @?= Just why
                mapPercent again.downloads @?= Nothing
                trouble Map.empty needed some @?= Nothing
                mapPercent some @?= Just 42
        , testCase "without an answer nothing is asked for until a while after, longer each time up to a minute" $ do
            let go _ [] = pure ()
                go phone' (seconds : rest) = do
                    let failed = fails NoAnswer phone'
                        early = wanting (needs [beside]) (later (seconds - 1) failed)
                        next = wanting (needs [beside]) (later 1 early)
                    asked early @?= Nothing
                    asked next @?= Just (Piece beside MapPart)
                    go next rest
            go (wanting (needs [fine]) empty) [10, 20, 40, 60, 60]
        , testCase "a sheet refused troubles itself alone, and is asked for again after ten minutes, or anew" $ do
            let both = needs [fine, beside]
                refused = wanting both (fails NotServed (wanting both empty))
                troubled sheet = trouble Map.empty Needed{center = [sheet], all = []} refused.downloads
            asked refused @?= Just (Piece beside MapPart)
            (troubled fine, troubled beside) @?= (Just NotServed, Nothing)
            let none = fails NotServed refused
            asked (wanting both (later 599 none)) @?= Nothing
            asked (wanting both (later 600 none)) @?= Just (Piece fine MapPart)
            asked (wanting both none{downloads = askAnew none.downloads}) @?= Just (Piece fine MapPart)
        , testCase "the trouble told is the finest sheet's at the center" $ do
            let needed = Needed{center = [coarse, fine], all = [coarse, fine]}
                failed = fails NotServed (wanting needed (fails Damaged (wanting needed empty)))
            trouble Map.empty needed failed.downloads @?= Just NotServed
            trouble (Map.singleton fine Held{map = "", kind = Vector, contours = Nothing, elevation = Nothing, origins = Map.empty}) needed failed.downloads
                @?= Just Damaged
        , testCase "a sheet on its way is put off for one needed in its place or at the center, but not for one elsewhere" $ do
            let first = wanting (needs [fine]) empty
                moved = wanting (needs [beside]) first
                number = (.downloads.number)
            asked moved @?= Just (Piece beside MapPart)
            let back = wanting Needed{center = [fine], all = [fine, beside]} moved
            asked back @?= Just (Piece fine MapPart)
            number back @?= 3
            number (wanting Needed{center = [fine], all = [fine, beside]} back) @?= 3
            number (wanting (needs [beside, fine]) back) @?= 3
        , testCase "what the service has of a sheet held is asked once a day, after all that the phone lacks" $ do
            let asking = wanting (needs [world, beside]) having{held = Map.insert beside (sheetWith "old") having.held}
                known = learns (Map.singleton MapPart "old") asking
            wants (wanting (needs [world, fine]) having) @?= Just (Lacking, Piece fine MapPart)
            wants asking @?= Just (Unsure, Piece world MapPart)
            let all' = learns Map.empty (wanting (needs [world]) having)
            wants (wanting (needs [world]) (later 86399 all')) @?= Nothing
            wants (wanting (needs [world]) (later 86400 all')) @?= Just (Unsure, Piece world MapPart)
            wants (wanting (needs [world]) known) @?= Nothing
        , testCase "another map than the one held is asked for, once, and is no news while it comes" $ do
            let older = wanting (needs [world]) (learns (Map.singleton MapPart "new") (wanting (needs [world]) having))
            wants older @?= Just (Older, Piece world MapPart)
            mapPercent (comes 42 older.downloads) @?= Nothing
            wants (wanting (needs [world, fine]) older) @?= Just (Lacking, Piece fine MapPart)
            -- Even if the app can't draw it, and so still holds the other.
            let undrawn = older{downloads = ended older.now Nothing older.downloads}
            wants (wanting (needs [world]) undrawn) @?= Nothing
        , testCase "nothing newer coming is no trouble, and is tried again after an hour, or anew" $
            for2 [NoAnswer, KeyRefused, DataSaved] $ \why -> do
                let failed = fails why (wanting (needs [world]) having)
                    center = Needed{center = [world, fine], all = []}
                trouble failed.held center failed.downloads @?= Nothing
                wants (wanting (needs [world]) (later 3599 failed)) @?= Nothing
                wants (wanting (needs [world]) (later 3600 failed)) @?= Just (Unsure, Piece world MapPart)
                wants (wanting (needs [world]) failed{downloads = askAnew failed.downloads}) @?= Just (Unsure, Piece world MapPart)
        , testCase "contours are put off for a map" $ do
            let contours = wanting (needs [fine]) (arrives Vector (wanting (needs [fine]) empty))
            asked contours @?= Just (Piece fine ContoursPart)
            asked (wanting (needs [fine, beside]) contours) @?= Just (Piece beside MapPart)
        ]
    where
        for2 = flip mapM_
        -- A phone that lacks nothing of the overview.
        having = empty{held = Map.singleton world (sheetWith "old")}
        sheetWith sha256 =
            Held
                { map = "map"
                , kind = Vector
                , contours = Just "contours"
                , elevation = Just "elevation"
                , origins = Map.singleton MapPart Origin{sha256, credits = []}
                }
        learns hashes phone' = phone'{downloads = learned phone'.now hashes phone'.downloads}
        wants phone' = (\coming -> (coming.need, coming.piece)) <$> phone'.downloads.coming
