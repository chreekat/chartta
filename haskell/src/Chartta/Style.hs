-- | The map's style, as MapLibre reads it: local files and nothing else
-- (ARCHITECTURE.md, decision 4).
module Chartta.Style (style, dimLayer, dimness) where

import Data.Aeson (Value, object, toJSON, (.=))
import Data.Aeson.Types (Pair)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text

import Chartta.Archive (Kind (..))
import Chartta.Sheets (Held (..), Sheet, deepest, sheetName)

-- | The sheets, each a file, the finer over the coarser, and over them all a
-- layer that dims them to this brightness.
style :: Map Sheet Held -> Double -> Value
style sheets brightness =
    object
        [ "version" .= (8 :: Int)
        , "glyphs" .= ("asset://glyphs/{fontstack}/{range}.pbf" :: Text)
        , "sources" .= Map.fromList (concat [sources (sheetName sheet) held | (sheet, held) <- Map.toList sheets])
        , "layers"
            .= ( [object ["id" .= ("background" :: Text), "type" .= ("background" :: Text), "paint" .= object ["background-color" .= ("#000000" :: Text)]]]
                    <> concat [layers sheet held | (sheet, held) <- Map.toAscList sheets]
                    <> [dim]
               )
        ]
    where
        sources name held =
            (name, source held.map held.kind)
                : [(contourSource name, source file Vector) | Just file <- [held.contours]]
        source file kind =
            object $
                ("url" .= ("pmtiles://file://" <> file)) : case kind of
                    Raster -> ["type" .= ("raster" :: Text), "tileSize" .= (256 :: Int)]
                    Vector -> ["type" .= ("vector" :: Text)]
        layers sheet held = case held.kind of
            Raster -> [object ["id" .= sheetName sheet, "type" .= ("raster" :: Text), "source" .= sheetName sheet]]
            -- Contours go over the land's colors, and under all else.
            Vector ->
                let name = sheetName sheet
                    (land, rest) = break ((== "water") . fst) openStreetMap
                 in (layer' name <$> land)
                        <> [ layer' (contourSource name) layer
                           | Just _ <- [held.contours]
                           , layer <- contourLines (deepest sheet)
                           ]
                        <> (layer' name <$> rest)
        layer' name (part, rest) = object (["id" .= (name <> "/" <> part), "source" .= name] <> rest)
        dim =
            object
                [ "id" .= dimLayer
                , "type" .= ("background" :: Text)
                , "paint" .= object ["background-color" .= ("#000000" :: Text), "background-opacity" .= dimness brightness]
                ]

contourSource :: Text -> Text
contourSource = (<> "/contours")

-- | The id of the layer that dims the sheets: black, as opaque as 'dimness'.
dimLayer :: Text
dimLayer = "dim"

-- | How opaque black must be to leave white at this brightness.
dimness :: Double -> Double
dimness brightness = 1 - brightness

-- | OpenStreetMap in Protomaps' schema, as the pipeline cuts it, bottom up:
-- land and its cover, water, ways, then labels. Ways a walker takes are drawn
-- dashed, in strong colors. Each has its name and what MapLibre wants but for
-- the source.
openStreetMap :: [(Text, [Pair])]
openStreetMap =
    [fill "earth" (ofKind "earth" ["earth"]) [] "#f4f1e8"]
        <> [ fill name (ofKind "landcover" [kind]) ["fill-antialias" .= False] color
           | (name, kind, color) <-
                [ ("cover_farmland", "farmland", "#efe9d4")
                , ("cover_grass", "grassland", "#e2ecc8")
                , ("cover_scrub", "scrub", "#d3dfb3")
                , ("cover_forest", "forest", "#bcd5a0")
                , ("cover_barren", "barren", "#dcd7ce")
                , ("cover_built", "urban_area", "#e2ddd6")
                , ("cover_glacier", "glacier", "#ffffff")
                ]
           ]
        <> [ fill name (ofKind "landuse" kinds) [] color
           | (name, kinds, color) <-
                [ ("farmland", ["farmland", "farmyard", "orchard"], "#efe9d4")
                , ("grass", ["grass", "grassland", "meadow", "park", "heath"], "#e2ecc8")
                , ("scrub", ["scrub"], "#d3dfb3")
                , ("wood", ["wood", "forest"], "#bcd5a0")
                , ("wetland", ["wetland", "marsh", "bog"], "#cfe0dc")
                , ("rock", ["bare_rock", "scree", "sand", "beach"], "#dcd7ce")
                , ("built", ["residential", "industrial", "commercial"], "#e2ddd6")
                ]
           ]
        <> [ line "military" (ofKind "landuse" ["military"]) ["line-width" .= (2 :: Int), dashes 3 2] "#c0392b"
           , fill "water" (shaped "Polygon") [] "#a9cde3"
           , line "waterway" (shaped "LineString") [wide 1.2] "#6aa6cc"
           , line "border" (ofKind "boundaries" ["country"]) ["line-width" .= (1.5 :: Double)] "#7b4fa0"
           , line "cliff" (ofKind "earth" ["cliff"]) ["line-width" .= (1.5 :: Double)] "#6b5d4f"
           , fill "building" [from "buildings", "minzoom" .= (13 :: Int)] [] "#b8b0a8"
           , line "minor_road" (ofKind "roads" ["minor_road", "other"]) [wide 1.5] "#9a9a9a"
           , line "major_road" (ofKind "roads" ["major_road", "highway"]) [wide 2.5] "#d08a30"
           , line "rail" (ofKind "roads" ["rail"]) [wide 1.5] "#555555"
           , line "track" (paths ["track"]) [wide 1.5, dashes 4 2] "#2f2f2f"
           , line "footpath" (paths ["path", "footway", "bridleway", "steps", "cycleway"]) [wide 1.5, dashes 2 1.5] "#b03a2e"
           , label "peak" (ofKind "pois" ["peak"] <> ["minzoom" .= (12 :: Int)]) (toJSON (12 :: Int)) "#5a4632"
           , label
                "place"
                [from "places"]
                (expression "match" [get "kind", toJSON ("locality" :: Text), toJSON (12 :: Int), toJSON (16 :: Int)])
                "#222222"
           ]
    where
        fill name what paint color =
            drawn "fill" name what ["paint" .= object (("fill-color" .= (color :: Text)) : paint)]
        label name what size color =
            drawn
                "symbol"
                name
                what
                [ "layout" .= object ["text-field" .= latinName, "text-font" .= ["NotoSansRegular" :: Text], "text-size" .= size]
                , "paint" .= object ["text-color" .= (color :: Text), "text-halo-color" .= ("#ffffff" :: Text), "text-halo-width" .= (1.5 :: Double)]
                ]
        ofKind layer kinds = [from layer, "filter" .= among "kind" kinds]
        paths details =
            [ from "roads"
            , "filter"
                .= expression "all" [expression "==" [get "kind", toJSON ("path" :: Text)], among "kind_detail" details]
            ]
        shaped shape =
            [from "water", "filter" .= expression "==" [expression "geometry-type" [], toJSON (shape :: Text)]]
        among property values = expression "in" [get property, expression "literal" [toJSON (values :: [Text])]]

        dashes :: Double -> Double -> Pair
        dashes on off = "line-dasharray" .= [on, off]
        -- This many dp at zoom 14, twice as many two zooms on.
        wide :: Double -> Pair
        wide width =
            "line-width"
                .= expression
                    "interpolate"
                    [ expression "exponential" [toJSON (1.4 :: Double)]
                    , expression "zoom" []
                    , toJSON (10 :: Int)
                    , toJSON (width / 4)
                    , toJSON (14 :: Int)
                    , toJSON width
                    , toJSON (18 :: Int)
                    , toJSON (width * 4)
                    ]

        -- As written there, or in English where that isn't in the Latin script,
        -- which the glyphs are for.
        latinName = expression "case" [expression "has" [toJSON ("script" :: Text)], orNone "name:en", orNone "name"]
        orNone property = expression "coalesce" [get property, toJSON Text.empty]

-- | Contours as the pipeline traces them, bottom up: a line on each step of
-- the zoom, a heavier one on every fifth, and those ones' heights;
-- for a sheet with vector tiles down to this zoom.
contourLines :: Int -> [(Text, [Pair])]
contourLines depth =
    [ line "contour" (every 1) ["line-width" .= (0.7 :: Double)] "#c09a78"
    , line "index_contour" (every 5) ["line-width" .= (1.1 :: Double)] "#a87450"
    , drawn
        "symbol"
        "contour_height"
        (every 5)
        [ "layout"
            .= object
                [ "symbol-placement" .= ("line" :: Text)
                , "text-field" .= expression "to-string" [get "ele"]
                , "text-font" .= ["NotoSansRegular" :: Text]
                , "text-size" .= (11 :: Int)
                  -- The digits' halos overlap, hiding the line between any two.
                , "text-letter-spacing" .= (-0.05 :: Double)
                ]
        , "paint"
            .= object
                [ "text-color" .= ("#8f5a35" :: Text)
                , "text-halo-color" .= ("#f4f1e8" :: Text)
                  -- As wide as MapLibre draws one, a quarter of the size.
                , "text-halo-width" .= (2.75 :: Double)
                ]
        ]
    ]
    where
        every nth =
            [from "contour", "filter" .= expression "==" [expression "%" [get "ele", step nth], toJSON (0 :: Int)]]
        -- How far apart they are, in meters, below zoom 4 and from each zoom on:
        -- as in the pipeline's contourSteps. Closer than this deep, MapLibre
        -- enlarges the lines there are.
        step :: Int -> Value
        step nth =
            expression
                "step"
                ( expression "zoom" []
                    : toJSON (1000 * nth)
                    : concat
                        [ [toJSON zoom, toJSON (meters * nth)]
                        | (zoom, meters) <- [(4 :: Int, 500), (6, 200), (8, 100), (10, 50), (12, 20), (13, 10), (14, 5)]
                        , zoom <= depth
                        ]
                )

line :: Text -> [Pair] -> [Pair] -> Text -> (Text, [Pair])
line name what paint color = drawn "line" name what ["paint" .= object (("line-color" .= color) : paint)]

-- | A layer of this type and name, what it draws and how.
drawn :: Text -> Text -> [Pair] -> [Pair] -> (Text, [Pair])
drawn kind name what how = (name, ("type" .= kind) : what <> how)

from :: Text -> Pair
from = ("source-layer" .=)

get :: Text -> Value
get property = expression "get" [toJSON property]

expression :: Text -> [Value] -> Value
expression operator arguments = toJSON (toJSON operator : arguments)
