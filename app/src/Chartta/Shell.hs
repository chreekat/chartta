-- | The TSD shell: the soft keys, menus and windows over the map, where each
-- is, and what a touch there is for (DESIGN.md, Screen layout).
module Chartta.Shell
    ( Screen (..)
    , Target (..)
    , drawing
    , targetAt
    , targets
    , fieldIn
    , scrollEnd
    , keyHeight
    , rowPitch
    , previewWindow
    , columnSlots
    , wrapped
    )
where

import Data.List (find, partition)
import Data.Maybe (catMaybes)
import Data.Set (Set)
import Data.Text (Text)
import Data.Text qualified as Text
import Numeric (showFFloat)

import Chartta.Camera (Point (..), Size (..))
import Chartta.Closing (Ahead (..))
import Chartta.Credits (Credit (..))
import Chartta.Drawing (Rect (..), Shape (..), Stroke (..), letterSize, letterWidth, lineAscent, lineHeight)
import Chartta.Look (Color (..), black, chromeInk, faded, gridSquare, white)
import Chartta.Mode
    ( Action (..)
    , KeyDisplay (..)
    , MapPage (..)
    , Menu (..)
    , Mode (..)
    , Opens (..)
    , SoftKey (..)
    , SoftKeys (..)
    , SubPage (..)
    , Visibility (..)
    , backMark
    , centerMark
    , downMark
    , expandMark
    , mapOf
    , onMark
    , softKeys
    , upMark
    )
import Chartta.PointMenu (Listing (..), Row (..))
import Chartta.PointPage (PointAction (..), Prompt (..), TextPrompt (..))
import Chartta.Points (Points, typeName)
import Chartta.Review (eteText)
import Chartta.RouteMenu (Band (..), Column (..), Picking (..), RoutesAction (..), columnsShown)
import Chartta.RoutePage (RouteAction (..), Window (..), rowsShown)
import Chartta.RoutePage qualified as RoutePage
import Chartta.Tracking (Freshness (..))

-- | All that the drawing depends on.
data Screen = Screen
    { size :: Size
    , mode :: Mode
    , offLimits :: Set Action
    , hue :: Double
    , brightness :: Double
    , gridStatus :: Text
    , mapPercent :: Maybe Int
      -- ^ How much of the map on its way is here.
    , credits :: [Credit]
      -- ^ What the LICENSE page lists.
    , advisories :: [Text]
    , position :: Maybe [Text]
      -- ^ The lines of the window that says where the phone is.
    , positionFreshness :: Freshness
    , heading :: Maybe Text
      -- ^ What a compass reads toward navigation's destination.
    , ahead :: Maybe Ahead
    , points :: Points
    , review :: Maybe [Text]
      -- ^ What is said of the point under review.
    , prompt :: Maybe Prompt
    , covered :: Double
      -- ^ How much of the display is behind the keyboard, from its bottom up.
    , box :: Maybe (Point, Point)
      -- ^ Two opposite corners of what a finger is drawing.
    , listing :: Maybe Listing
    , route :: Maybe Window
    , band :: Maybe Band
    , scrolled :: Double
      -- ^ How far the open list is, in dp.
    }
    deriving (Eq, Show)

-- | What a finger landing somewhere is for, if not for the map.
data Target
    = Press Action
    | -- | A drag up or down in a menu; a tap closes it.
      InMenu Menu
    | -- | The list of licenses.
      Scroll
    | -- | A list of rows: a drag scrolls it, and a tap does this.
      InRows (Maybe Action)
    | ClearAdvisories
    | -- | It does nothing, nor does the map have it.
      Dead
    deriving (Eq, Show)

-- | Something on the display: how it looks, and what touches it takes.
data Piece = Piece [Shape] [(Rect, Target)]

drawing :: Screen -> [Shape]
drawing screen = concat [shapes | Piece shapes _ <- pieces screen]

-- | What the touches of each place are for, the topmost first.
targets :: Screen -> [(Rect, Target)]
targets screen = reverse (concat [places | Piece _ places <- pieces screen])

targetAt :: Screen -> Point -> Maybe Target
targetAt screen at = snd <$> find (inside . fst) (targets screen)
    where
        inside rect = at.x >= rect.left && at.x < rect.right && at.y >= rect.top && at.y < rect.bottom

-- The measures of the keys and their places.

-- | The least a gloved thumb can hit without looking, and the pitch of the
-- side columns.
keyHeight :: Double
keyHeight = 56

columnSlots :: Int
columnSlots = 6

-- | Between a key's box and the display's edge.
edgeMargin :: Double
edgeMargin = 8

-- | Of a key's box, and of a window's.
boxWidth :: Double
boxWidth = 2.5

-- | Between a label and its box.
boxMargin :: Double
boxMargin = 1

-- | How high the arrow over the label of a sub-page's key is.
arrowHeight :: Double
arrowHeight = 8

-- | The bottom of the side columns above the display's: room for the bottom
-- row and a window over it.
columnBottom :: Double
columnBottom = 1.8 * keyHeight

-- | The bottom of the top row above the display's.
topRowBottom :: Double
topRowBottom = columnBottom + columnHeight

columnTop :: Size -> Double
columnTop size = size.height - topRowBottom

columnHeight :: Double
columnHeight = fromIntegral columnSlots * keyHeight

-- | The lines of the rows' four keys, as many of their pitches in from each
-- side as on the MPD.
rowsInset :: Double
rowsInset = 1.4

-- | The pitch of a row's keys on a display this wide.
rowPitch :: Double -> Double
rowPitch width = width / (2 * rowsInset + 3)

data Side = LeftSide | RightSide
    deriving (Eq)

-- | Everything over the map, from the bottom up.
pieces :: Screen -> [Piece]
pieces screen
    | screen.size.width <= 0 || screen.size.height <= 0 = []
    | otherwise =
        catMaybes
            [ if page.grid == Shown then Just (gridLines size) else Nothing
            , drawnBox ink <$> screen.box
            , if page.grid == Shown then Just (statusWindow size ink 0 screen.gridStatus) else Nothing
            , case screen.mode of LicenseMode _ -> Just (licenses size ink screen.credits screen.scrolled); _ -> Nothing
            ]
            <> [menuPiece menu | MapMode MapPage{menu = Just menu} <- [screen.mode]]
            <> [ question size ink 2 ["YES", "NO"] "DEL"
               | MapMode MapPage{subPage = DeletingMaps, menu} <- [screen.mode]
               , menu `notElem` [Just BrightnessMenu, Just HueMenu]
               ]
            <> [ question size ink 2 ["YES", "NO"] "DEL"
               | Just (Just yes) <- [lookup 2 (zip [0 :: Int ..] keys.left)]
               , yes.action == OnPoints DeletePoints
               ]
            <> maybe [] (routeBand size ink screen.scrolled) screen.band
            <> [ case picking of
                    Emptying (Just _) -> question size ink 3 ["YES", "NO"] "DEL"
                    _ -> question size ink 3 ["NEW", "DELETE"] "RTE"
               | RouteMenuMode _ picking <- [screen.mode]
               ]
            <> maybe [] (pointList size ink screen.scrolled) screen.listing
            <> maybe [] (routeWindow size ink screen.scrolled) screen.route
            <> column LeftSide keys.left
            <> column RightSide keys.right
            <> [topKey size ink slot key | (slot, Just key) <- zip [0 ..] keys.top]
            <> [rowKey size ink slot key | (slot, Just key) <- zip [0 ..] keys.bottom]
            <> [headingBox size fresh text | Just text <- [screen.heading]]
            <> [aheadWindow size fresh it | Just it <- [screen.ahead]]
            <> [ infoWindow size fresh lines'
               | Just lines' <- [screen.position]
               ]
            <> [infoWindow size ink lines' | Just lines' <- [screen.review], screen.prompt == Nothing]
            <> [promptWindow screen prompt | Just prompt <- [screen.prompt]]
            <> [strip size ink screen.advisories | not (null screen.advisories)]
            <> [bezel size | page.frame == Shown]
            -- The bezel's frame would cross it.
            <> [ statusWindow size ink 1 ("MAP " <> Text.justifyRight 2 ' ' (Text.pack (show part)) <> "%")
               | MapMode _ <- [screen.mode]
               , Just part <- [screen.mapPercent]
               , part < 100
               ]
    where
        size = screen.size
        page = mapOf screen.mode
        ink = chromeInk screen.hue
        -- Of what depends on where the phone is.
        fresh = if screen.positionFreshness == Stale then faded 0.5 ink else ink
        keys = softKeys screen.offLimits screen.points screen.mode
        column side slots = [sideKey size ink side slot key | (slot, Just key) <- zip [0 ..] slots]
        menuPiece menu = case menu of
            ZoomMenu -> scale menu RightSide "ZOOM" "OUT" Nothing "IN"
            BrightnessMenu -> scale menu LeftSide "BRIGHT" "HI" (Just (percent screen.brightness)) "LO"
            HueMenu -> scale menu LeftSide "HUE" "" (Just (number screen.hue <> "°")) ""
        scale = dragMenu size ink
        percent part = number (100 * part) <> "%"
        number value = Text.pack (show (round value :: Int))

-- | A line of text at a point, on its own backdrop.
label :: Color -> Point -> Text -> Shape
label ink at = Words at letterSize ink (Just black)

textWidth :: Text -> Double
textWidth text = letterWidth letterSize * fromIntegral (Text.length text)

rowHeight :: Double
rowHeight = lineHeight letterSize

-- | A key's box and what is in it, given where the box is by its size, and
-- which side of the box its lines are against: -1, 0 or 1.
keyFace :: Color -> SoftKey -> Double -> (Size -> Point) -> [Shape]
keyFace fullInk key against place =
    [Box box 0 Nothing (Just (Stroke ink boxWidth)) | key.display `elem` [Boxed, Partial]]
        <> [ Box value 0 Nothing (Just (Stroke ink boxWidth))
           | key.display == Entering
           , (top, line) : _ <- [drop 1 rows]
           , let value =
                    Rect
                        { left = inner - textInset
                        , top = first + top - valueOverhang
                        , right = inner + textWidth line + textInset
                        , bottom = first + top + rowHeight + valueOverhang
                        }
           ]
        <> [pageArrow ink Point{x = inner, y = at.y + boxWidth + boxMargin} wide | key.opens == SubPage]
        <> if key.label == centerMark
            then crosshairs ink Point{x = inner + wide / 2, y = first + crosshairsSize / 2}
            else
                if key.label `elem` arrows
                    then pagingArrow ink key.label Point{x = inner, y = first}
                    else
                        [ label
                            ink
                            Point{x = inner + (wide - textWidth line) * (against + 1) / 2, y = first + top}
                            line
                        | (top, line) <- rows
                        ]
    where
        rows = labelRows key
        wide = labelWidth key
        ink = if key.display == Partial then faded 0.6 fullInk else fullInk
        over = if key.opens == SubPage then arrowHeight + boxMargin else 0
        boxSize =
            Size
                { width = wide + 2 * textInset
                , height = labelHeight key + over + 2 * textInset
                }
        at = place boxSize
        box = Rect{left = at.x, top = at.y, right = at.x + boxSize.width, bottom = at.y + boxSize.height}
        inner = at.x + textInset
        first = at.y + textInset + over

-- | Of what is drawn for a key's label.
labelWidth, labelHeight :: SoftKey -> Double
labelWidth key
    | key.label == centerMark = crosshairsSize
    | key.label `elem` arrows = (pagingSize key.label).width
    | otherwise = maximum (0 : (textWidth <$> Text.lines key.label))
labelHeight key
    | key.label == centerMark = crosshairsSize
    | key.label `elem` arrows = (pagingSize key.label).height
    | otherwise = maximum (0 : ((+ rowHeight) . fst <$> labelRows key))

-- | The labels that are drawn as the MPD's hollow paging arrows.
arrows :: [Text]
arrows = [backMark, onMark, upMark, downMark, expandMark]

pagingSize :: Text -> Size
pagingSize mark
    | mark `elem` [upMark, downMark] = Size{width = arrowWidth, height = 26}
    -- With a short shaft.
    | mark == expandMark = Size{width = 17, height = arrowWidth}
    | otherwise = Size{width = 26, height = arrowWidth}

arrowWidth :: Double
arrowWidth = 14

-- | One of these, from its top left corner.
pagingArrow :: Color -> Text -> Point -> [Shape]
pagingArrow ink mark at = [Area outline black, Lines (outline <> take 2 outline) (Stroke ink 1.5)]
    where
        Size{width, height} = pagingSize mark
        long = max width height
        neck = long - 0.75 * arrowWidth
        outline =
            [ if mark `elem` [upMark, downMark]
                then Point{x = at.x + across * arrowWidth, y = at.y + reached}
                else Point{x = at.x + reached, y = at.y + across * arrowWidth}
            | (along, across) <- [(0, 0.3), (neck, 0.3), (neck, 0), (long, 0.5), (neck, 1), (neck, 0.7), (0, 0.7)]
            , let reached = if mark `elem` [onMark, downMark] then along else long - along
            ]

-- | The lines of a key's label, each with how far down it is. A value under a
-- name that ends in @>@ has room for the box around it.
labelRows :: SoftKey -> [(Double, Text)]
labelRows key = case Text.lines key.label of
    [name, value] | ">" `Text.isSuffixOf` name -> [(0, name), (rowHeight + valueOverhang + boxMargin - lineRoom, value)]
    texts -> zip (iterate (+ rowHeight) 0) texts

-- | How far the box around a value reaches above and below its line.
valueOverhang :: Double
valueOverhang = textInset - lineRoom

-- | How far a line's letters reach below it.
lineRoom :: Double
lineRoom = rowHeight - lineAscent letterSize

crosshairsSize :: Double
crosshairsSize = 24

-- | About a point: a ring, and four lines across it that leave its middle
-- open.
crosshairs :: Color -> Point -> [Shape]
crosshairs ink at =
    Box circle (ring + 1) (Just black) (Just (Stroke ink 2))
        : [Lines [out x y (ring * 0.4), out x y half] (Stroke ink 2) | (x, y) <- [(1, 0), (-1, 0), (0, 1), (0, -1)]]
    where
        half = crosshairsSize / 2
        ring = half * 0.55
        circle = Rect{left = at.x - ring - 1, top = at.y - ring - 1, right = at.x + ring + 1, bottom = at.y + ring + 1}
        out x y far = Point{x = at.x + x * far, y = at.y + y * far}

-- | From a box's outside to the text in it.
textInset :: Double
textInset = boxWidth + boxMargin

-- | What a touch of a key is for.
pressing :: SoftKey -> Target
pressing key = if key.display == Disabled then Dead else Press key.action

-- | The arrow over a sub-page key's label, as wide as that.
pageArrow :: Color -> Point -> Double -> Shape
pageArrow ink at wide =
    Lines
        [ Point{x = at.x + 1, y = middle}
        , tip
        , Point{x = tip.x - head', y = middle - head'}
        , tip
        , Point{x = tip.x - head', y = middle + head'}
        ]
        (Stroke ink 1.5)
    where
        middle = at.y + arrowHeight / 2
        tip = Point{x = at.x + wide - 1, y = middle}
        head' = arrowHeight / 2 - 1

-- | A key of a side column. Its cell is as wide as its label and margins, so
-- that the map beside a short one takes the touch.
sideKey :: Size -> Color -> Side -> Int -> SoftKey -> Piece
sideKey size ink side slot = sideKeyAt size ink side (columnTop size + fromIntegral slot * keyHeight)

-- | The same with its cell's top this far down.
sideKeyAt :: Size -> Color -> Side -> Double -> SoftKey -> Piece
sideKeyAt size ink side top key = Piece (bar <> face) [(cell, pressing key)]
    where
        face = keyFace ink key (if side == LeftSide then -1 else 1) $ \box ->
            Point
                { x = if side == LeftSide then edgeMargin else size.width - edgeMargin - box.width
                , y = top + (keyHeight - box.height) / 2
                }
        wide = labelWidth key + 2 * (textInset + edgeMargin)
        cell = case side of
            LeftSide -> Rect{left = 0, top, right = wide, bottom = top + keyHeight}
            RightSide -> Rect{left = size.width - wide, top, right = size.width, bottom = top + keyHeight}
        -- As high as the label's box, flush with the display's edge.
        high = labelHeight key + 2 * textInset
        middle = top + keyHeight / 2
        bar =
            [ Box edge 0 (Just ink) Nothing
            | key.display == Disabled
            , let edge = case side of
                    LeftSide -> Rect{left = 0, top = middle - high / 2, right = 5, bottom = middle + high / 2}
                    RightSide ->
                        Rect
                            { left = size.width - 5
                            , top = middle - high / 2
                            , right = size.width
                            , bottom = middle + high / 2
                            }
            ]

-- | A key of the bottom row. The middle two have their labels beside their
-- lines, on the outer side, clear of the command heading between them: the
-- TSD's exception. The last starts at its line too, clear of the third. Arrows
-- are centered.
rowKey :: Size -> Color -> Int -> SoftKey -> Piece
rowKey size ink slot key = Piece face [(cell, pressing key)]
    where
        pitch = rowPitch size.width
        line = (rowsInset + fromIntegral slot) * pitch
        cell =
            Rect{left = line - pitch / 2, top = size.height - keyHeight, right = line + pitch / 2, bottom = size.height}
        face = keyFace ink key 0 $ \box ->
            Point
                { x = case slot of
                    _ | key.label `elem` arrows -> line - box.width / 2
                    1 -> line + textInset - box.width
                    _ | slot >= 2 -> line - textInset
                    _ -> line - box.width / 2
                , y = size.height - edgeMargin - box.height
                }

-- | A key of the top row, centered on its line. Its label is where one under an
-- arrow would be.
topKey :: Size -> Color -> Int -> SoftKey -> Piece
topKey size ink slot key = Piece face [(cell, pressing key)]
    where
        pitch = rowPitch size.width
        line = (rowsInset + fromIntegral slot) * pitch
        bottom = columnTop size
        cell = Rect{left = line - pitch / 2, top = bottom - keyHeight, right = line + pitch / 2, bottom}
        face = keyFace ink key 0 $ \box ->
            Point{x = line - box.width / 2, y = cell.top + edgeMargin + arrowHeight + boxMargin}

-- | PT MENU's page, over the whole display but for the rows of keys: which page
-- of the points this is, and a row for each point, with its key at the right.
pointList :: Size -> Color -> Double -> Listing -> [Piece]
pointList size ink scrolled it =
    [ Piece
        (Box whole 0 (Just black) Nothing : pageOf ink (rowsInset * pitch + pitch / 2) pageTop it.page it.pages)
        [(whole, Dead), (view, InRows Nothing)]
    ]
        <> (clipped <$> (concatMap row plain <> concatMap row expanded))
    where
        pitch = rowPitch size.width
        whole = Rect{left = 0, top = 0, right = size.width, bottom = size.height}
        view = Rect{left = 0, top = columnTop size, right = size.width, bottom = size.height - columnBottom}
        pageTop = columnTop size - keyHeight + edgeMargin + arrowHeight + boxMargin
        (expanded, plain) = partition (.expanded) it.rows
        clipped (Piece shapes places) =
            Piece [Inside view shapes] [(cut, target) | (rect, target) <- places, Just cut <- [within rect]]
        within rect
            | top < bottom = Just Rect{left = rect.left, top, right = rect.right, bottom}
            | otherwise = Nothing
            where
                top = max view.top rect.top
                bottom = min view.bottom rect.bottom
        row its =
            [ Piece face [(Rect{left = 0, top, right = size.width, bottom = top + keyHeight}, InRows (Just (Acquire its.index)))]
            , let Piece key places =
                    sideKeyAt
                        size
                        ink
                        RightSide
                        top
                        (SoftKey expandMark Nowhere (if its.expanded then Boxed else Plain) (Expand its.index))
               in Piece key [(cell, InRows (Just (Expand its.index))) | (cell, _) <- places]
            ]
            where
                top = view.top + fromIntegral its.order * keyHeight - scrolled
                middle = top + keyHeight / 2
                face
                    | its.expanded =
                        let high = windowHeight (length its.lines)
                            wide = maximum (0 : (textWidth <$> its.lines)) + 2 * windowInset
                         in linesIn
                                ink
                                Rect
                                    { left = edgeMargin
                                    , top = middle - high / 2
                                    , right = edgeMargin + wide
                                    , bottom = middle + high / 2
                                    }
                                its.lines
                    | otherwise = [label ink Point{x = edgeMargin, y = middle - rowHeight / 2} line | line <- its.lines]

-- | Where RT MENU has the map: over the top row, across the display.
previewWindow :: Size -> Rect
previewWindow size =
    Rect
        { left = edgeMargin
        , top = edgeMargin
        , right = size.width - edgeMargin
        , bottom = columnTop size - keyHeight - edgeMargin
        }

-- | RT MENU's page, over the whole display but for the map's window, if the
-- current route has points: a column for each route, its name where the top
-- row's keys are, and which page of them this is.
routeBand :: Size -> Color -> Double -> Band -> [Piece]
routeBand size ink scrolled it =
    [ Piece
        ( cover
            <> [Box window corner Nothing (Just (Stroke ink boxWidth))]
            <> pageOf ink (rowsInset * pitch + pitch / 2) (size.height - edgeMargin - 2 * lineHeight smallSize) it.page it.pages
        )
        [(whole, Dead), (view, InRows Nothing)]
    ]
        <> (column <$> it.columns)
    where
        whole = Rect{left = 0, top = 0, right = size.width, bottom = size.height}
        window = previewWindow size
        corner = 8
        pitch = rowPitch size.width
        top = columnTop size - keyHeight
        -- A name, with CURRENT under it, over a box for six lines.
        currentTop = top + edgeMargin + 2 * textInset + rowHeight
        boxTop = currentTop + rowHeight
        view =
            Rect
                { left = (rowsInset - 0.5) * pitch
                , top
                , right = (rowsInset - 0.5 + fromIntegral columnsShown) * pitch
                , bottom = boxTop + 6 * 18 + 2 * (edgeMargin + boxWidth)
                }
        shut rect = Box rect 0 (Just black) Nothing
        cover
            | not it.open = [shut whole]
            | otherwise =
                -- They lie over each other a little, for no seam to show.
                [ shut Rect{left = 0, top = 0, right = size.width, bottom = window.top}
                , shut Rect{left = 0, top = window.bottom, right = size.width, bottom = size.height}
                , shut Rect{left = 0, top = window.top - 1, right = window.left, bottom = window.bottom + 1}
                , shut Rect{left = window.right, top = window.top - 1, right = size.width, bottom = window.bottom + 1}
                ]
                    -- What a round corner leaves of a square one.
                    <> [ Area
                            ( Point{x = x + side, y = y + up}
                                : [ Point{x = x - side * corner * (1 - cos turn), y = y - up * corner * (1 - sin turn)}
                                  | n <- [0 .. 6 :: Int]
                                  , let turn = pi / 2 * fromIntegral n / 6
                                  ]
                            )
                            black
                       | (x, side) <- [(window.left, -1), (window.right, 1)]
                       , (y, up) <- [(window.top, -1), (window.bottom, 1)]
                       ]
        column its =
            Piece
                [ Inside view $
                    keyFace
                        ink
                        (SoftKey its.name Nowhere (if its.boxed then Boxed else Plain) (OnRoutes (PressColumn its.name)))
                        0
                        (\around -> Point{x = middle - around.width / 2, y = top + edgeMargin})
                        <> [label ink Point{x = middle - textWidth current / 2, y = currentTop} current | its.current]
                        <> [Box box corner Nothing (Just (Stroke ink boxWidth))]
                        <> [ label ink Point{x = box.left + boxWidth + edgeMargin, y = box.top + boxWidth + edgeMargin + n * rowHeight} line
                           | (n, line) <- zip [0 ..] its.lines
                           ]
                ]
                [(cell, InRows (Just (OnRoutes (PressColumn its.name)))) | cell.left < cell.right]
            where
                left = view.left + fromIntegral its.order * pitch - scrolled
                middle = left + pitch / 2
                current = "CURRENT"
                box =
                    Rect{left = left + boxMargin, top = boxTop, right = left + pitch - boxMargin, bottom = view.bottom}
                cell = Rect{left = max view.left left, top, right = min view.right (left + pitch), bottom = view.bottom}

-- | Which page of a list this is, in two lines about this middle, from this far
-- down.
pageOf :: Color -> Double -> Double -> Int -> Int -> [Shape]
pageOf ink middle top page pages =
    [ Words
        Point{x = middle - letterWidth smallSize * fromIntegral (Text.length text) / 2, y}
        smallSize
        ink
        (Just black)
        text
    | (text, y) <- zip ["PAGE", number page <> "/" <> number pages] (iterate (+ lineHeight smallSize) top)
    ]
    where
        number = Text.pack . show

-- | Of the letters that are smaller than the keys'.
smallSize :: Double
smallSize = 11.5

-- | The current route from R5 up to R2, its name down the window's border.
routeWindow :: Size -> Color -> Double -> Window -> [Piece]
routeWindow size ink scrolled it =
    Piece (sideBox ink RightSide rect it.name) [(rect, InRows Nothing)] : (row <$> it.rows)
    where
        top = columnTop size + keyHeight
        bottom = top + fromIntegral rowsShown * keyHeight
        wide = maximum (textWidth "END" : [textWidth its.text | its <- it.rows]) + 2 * (textInset + edgeMargin)
        rect = Rect{left = size.width - wide, top, right = size.width, bottom}
        view = Rect{left = rect.left + boxWidth, top = top + boxWidth, right = rect.right, bottom = bottom - boxWidth}
        row its = Piece [Inside view (face <> underline)] [(cell, InRows action) | cell.top < cell.bottom]
            where
                rowTop = bottom - fromIntegral (its.place + 1) * keyHeight + scrolled
                press = OnRoute (PressRow its.place)
                action = if its.live then Just press else Nothing
                cell =
                    Rect
                        { left = rect.left
                        , top = max top rowTop
                        , right = rect.right
                        , bottom = min bottom (rowTop + keyHeight)
                        }
                display
                    | not its.live = Disabled
                    | its.chosen = Boxed
                    | otherwise = Plain
                Piece face _ = sideKeyAt size ink RightSide rowTop (SoftKey its.text Nowhere display press)
                under = rowTop + (keyHeight + rowHeight) / 2
                right = size.width - edgeMargin - textInset
                underline =
                    [ Lines
                        [Point{x = right - textWidth its.text, y = under}, Point{x = right, y = under}]
                        (Stroke ink 1.5)
                    | its.next
                    ]

-- | A menu over a whole side column, open to the display's edge, its title
-- written down its inner border: what a drag up gives, the value now, and
-- what a drag down gives.
dragMenu :: Size -> Color -> Menu -> Side -> Text -> Text -> Maybe Text -> Text -> Piece
dragMenu size ink menu side name high now low = Piece shapes [(rect, InMenu menu)]
    where
        -- For values of four characters.
        wide = (4 + 2 * 0.9) * letterWidth letterSize + 2 * edgeMargin
        top = size.height - columnBottom - columnHeight
        bottom = size.height - columnBottom
        rect = case side of
            LeftSide -> Rect{left = 0, top, right = wide, bottom}
            RightSide -> Rect{left = size.width - wide, top, right = size.width, bottom}
        middle = (rect.left + rect.right) / 2
        centered at y text = label ink Point{x = at - textWidth text / 2, y} text
        shapes =
            sideBox ink side rect name
                <> [centered middle (top + edgeMargin) high | not (Text.null high)]
                <> [centered middle ((top + bottom - rowHeight) / 2) value | Just value <- [now]]
                <> [centered middle (bottom - edgeMargin - rowHeight) low | not (Text.null low)]

-- | What goes behind two keys with these labels at the left, the upper one in
-- this slot: a box like a menu's.
question :: Size -> Color -> Int -> [Text] -> Text -> Piece
question size ink slot labels name = Piece (sideBox ink LeftSide rect name) [(rect, Dead)]
    where
        top = columnTop size + fromIntegral slot * keyHeight
        wide = maximum (textWidth <$> labels) + 2 * (textInset + edgeMargin)
        rect = Rect{left = 0, top, right = wide, bottom = top + 2 * keyHeight}

-- | A box at a side of the display and open to it, with a name written down
-- its inner border.
sideBox :: Color -> Side -> Rect -> Text -> [Shape]
sideBox ink side rect name =
    [ Box rect 0 (Just black) Nothing
    , Lines
        [ Point{x = outer, y = rect.top + boxWidth / 2}
        , Point{x = inner, y = rect.top + boxWidth / 2}
        , Point{x = inner, y = rect.bottom - boxWidth / 2}
        , Point{x = outer, y = rect.bottom - boxWidth / 2}
        ]
        (Stroke ink boxWidth)
    ]
        <> [ label ink Point{x = inner - textWidth letter / 2, y = firstLetter + n * rowHeight} letter
           | (n, letter) <- zip [0 ..] letters
           ]
    where
        (inner, outer) = case side of
            LeftSide -> (rect.right - boxWidth / 2, rect.left)
            RightSide -> (rect.left + boxWidth / 2, rect.right)
        letters = Text.chunksOf 1 name
        firstLetter = (rect.top + rect.bottom - rowHeight * fromIntegral (length letters)) / 2

-- | The display's grid, one crossing at the center, thin and dark over the
-- map.
gridLines :: Size -> Piece
gridLines size = Piece (across <> down) []
    where
        square = gridSquare size
        along length' = takeWhile (< length') (iterate (+ square) (remainder (length' / 2)))
        remainder half = half - square * fromIntegral (floor (half / square) :: Int)
        thin = Stroke (Color 0x4d000000) 1
        down = [Lines [Point{x, y = 0}, Point{x, y = size.height}] thin | x <- along size.width]
        across = [Lines [Point{x = 0, y}, Point{x = size.width, y}] thin | y <- along size.height]

-- | A small window at the top row's right end. The first's line, how large the
-- grid's squares are, rests on where that row's labels do; the next is over
-- it.
statusWindow :: Size -> Color -> Double -> Text -> Piece
statusWindow size ink place text =
    Piece [Box rect (high / 2) (Just black) (Just (Stroke ink boxWidth)), Words at small ink (Just black) text] []
    where
        small = 11.5
        high = lineHeight small + 2 * (1 + boxWidth)
        wide = letterWidth small * fromIntegral (Text.length text) + 2 * (6 + boxWidth)
        right = size.width - edgeMargin
        labelBaseline = edgeMargin + arrowHeight + boxMargin + textInset + lineAscent letterSize
        bottom = size.height - topRowBottom - keyHeight + labelBaseline - place * (high + 2)
        rect = Rect{left = right - wide, top = bottom - high, right, bottom}
        at = Point{x = rect.left + 6 + boxWidth, y = rect.top + 1 + boxWidth}

-- | Between the bottom row's middle keys, on the line that their labels stand on.
headingBox :: Size -> Color -> Text -> Piece
headingBox size ink text =
    Piece
        [Box rect (high / 2) (Just black) (Just (Stroke ink boxWidth)), Words at large ink (Just black) text]
        [(rect, Dead)]
    where
        -- Than the keys'.
        large = 16
        high = lineHeight large + 2 * (1 + boxWidth)
        wide = letterWidth large * fromIntegral (Text.length text) + 2 * (6 + boxWidth)
        bottom = size.height - edgeMargin - textInset - lineRoom
        rect = Rect{left = (size.width - wide) / 2, top = bottom - high, right = (size.width + wide) / 2, bottom}
        at = Point{x = rect.left + 6 + boxWidth, y = rect.top + 1 + boxWidth}

-- | Navigation's destination and how far that is, over the speed toward it and
-- the time left, in fixed columns: the numbers are the larger.
aheadWindow :: Size -> Color -> Ahead -> Piece
aheadWindow size ink it =
    Piece
        ( Box rect 8 (Just black) (Just (Stroke ink boxWidth))
            : [ small nameAt it.name
              , big (numbersEnd - bigWidth distance) firstLine distance
              , small numbersEnd (" " <> unit)
              , big nameAt secondLine (Text.justifyRight 3 ' ' (whole (maybe 0 id it.speed)))
              ]
                <> [big (numbersEnd - bigWidth text) secondLine text | Just text <- [eteText <$> it.time]]
        )
        [(rect, Dead)]
    where
        (distance, unit) = case it.distance of
            Nothing -> ("", "")
            Just km
                -- As whole meters.
                | km < 0.2 -> (whole (km * 1000), "M")
                | otherwise -> (Text.pack (showFFloat (Just 1) km ""), "KM")
        whole value = Text.pack (show (round value :: Int))
        large = 19
        bigWidth text = letterWidth large * fromIntegral (Text.length text)
        big x y text = Words Point{x, y} large ink (Just black) text
        -- On the first line of the larger.
        small x = label ink Point{x, y = firstLine + lineAscent large - lineAscent letterSize}
        nameAt = rect.left + windowInset
        numbersEnd = nameAt + 3 * letterWidth letterSize + 7 * letterWidth large
        firstLine = rect.top + boxWidth + lineRoom
        secondLine = firstLine + lineHeight large
        left = (rowsInset - 0.5) * rowPitch size.width
        -- Only its border is behind the window of the phone's place.
        bottom = size.height - keyHeight - edgeMargin - windowHeight 2 + boxWidth
        rect =
            Rect
                { left
                , top = bottom - 2 * (lineHeight large + lineRoom + boxWidth)
                , right = left + 2 * windowInset + 6 * letterWidth letterSize + 7 * letterWidth large
                , bottom
                }

-- | Where the phone is, or what is known of a point, just above the bottom
-- row, where the TSD's review window sits.
infoWindow :: Size -> Color -> [Text] -> Piece
infoWindow size ink texts =
    Piece
        (linesIn ink rect texts)
        [(rect, Dead)]
    where
        high = windowHeight (length texts)
        wide = maximum (0 : (textWidth <$> texts)) + 2 * windowInset
        bottom = size.height - keyHeight - edgeMargin
        rect = Rect{left = (size.width - wide) / 2, top = bottom - high, right = (size.width + wide) / 2, bottom}

-- | A window with these lines.
linesIn :: Color -> Rect -> [Text] -> [Shape]
linesIn ink rect texts =
    Box rect 8 (Just black) (Just (Stroke ink boxWidth))
        : [ label ink Point{x = rect.left + windowInset, y = rect.top + boxWidth + lineRoom + n * rowHeight} line
          | (n, line) <- zip [0 ..] texts
          ]

-- | Of a window with so many lines. Its padding is what makes its lines look
-- evenly spaced.
windowHeight :: Int -> Double
windowHeight texts = fromIntegral texts * rowHeight + 2 * (lineRoom + boxWidth)

-- | From a window's side to its text.
windowInset :: Double
windowInset = 3 + boxWidth

-- | Asks for a type, listed beside it from its line up, or for a text.
promptWindow :: Screen -> Prompt -> Piece
promptWindow screen = \case
    TypePrompt text ->
        let window = promptRect screen (textWidth text + 2 * windowInset)
            dim = faded 0.8 ink
            high = 0.75 * keyHeight
            -- From a choice's edge to the box around them all.
            inset = (high - windowHeight 1) / 2
            left = window.right - boxWidth
            right = left + maximum (textWidth . typeName <$> kinds) + 2 * windowInset
            rows =
                [ (kind, Rect{left, top = bottom - high, right, bottom})
                | (n, kind) <- zip [0 ..] (reverse kinds)
                , let bottom = window.bottom + inset - n * high
                ]
         in Piece
                ( [ Box window 0 (Just black) (Just (Stroke dim boxWidth))
                  , Words (textAt window) letterSize dim Nothing text
                  , Box
                        Rect{left, top = window.bottom + 2 * inset - fromIntegral (length kinds) * high, right, bottom = window.bottom}
                        0
                        (Just black)
                        (Just (Stroke ink boxWidth))
                  ]
                    <> [ label ink Point{x = left + windowInset, y = row.top + (high - rowHeight) / 2} (typeName kind)
                       | (kind, row) <- rows
                       ]
                )
                ((window, Dead) : [(row, Press (OnPoints (Choose kind))) | (kind, row) <- rows])
    AnyText asked ->
        let window = promptRect screen (screen.size.width - 2 * edgeMargin)
         in Piece
                [Box window 0 (Just black) (Just (Stroke ink boxWidth)), label ink (textAt window) asked.prompt]
                [(window, Dead)]
    where
        ink = chromeInk screen.hue
        kinds = [minBound ..]

-- | A prompt's window of this width, where the review window is, or above the
-- keyboard.
promptRect :: Screen -> Double -> Rect
promptRect screen wide = Rect{left = edgeMargin, top = bottom - windowHeight 1, right = edgeMargin + wide, bottom}
    where
        bottom = screen.size.height - edgeMargin - max keyHeight screen.covered

textAt :: Rect -> Point
textAt window = Point{x = window.left + windowInset, y = window.top + boxWidth + lineRoom}

-- | Where a text is to be typed, if one is asked for: one line, right after its
-- prompt.
fieldIn :: Screen -> Maybe (Rect, TextPrompt)
fieldIn screen = case screen.prompt of
    Just (AnyText asked) ->
        let window = promptRect screen (screen.size.width - 2 * edgeMargin)
            at = textAt window
         in Just
                ( Rect
                    { left = at.x + textWidth asked.prompt
                    , top = at.y
                    , right = window.right - windowInset
                    , bottom = at.y + rowHeight
                    }
                , asked
                )
    _ -> Nothing

-- | What a finger is drawing around the points that it selects.
drawnBox :: Color -> (Point, Point) -> Piece
drawnBox ink (a, b) = Piece [Box rect 0 Nothing (Just (Stroke ink 2))] []
    where
        rect = Rect{left = min a.x b.x, top = min a.y b.y, right = max a.x b.x, bottom = max a.y b.y}

-- | The bezel, after the MPD's: a tick where each button's line meets the
-- display's edge, and the control area framed.
bezel :: Size -> Piece
bezel size = Piece (ticks <> [Box area 0 Nothing (Just (Stroke (Color 0xdd00ffff) 2))]) []
    where
        top = size.height - topRowBottom - keyHeight
        area = Rect{left = 0, top, right = size.width, bottom = size.height}
        ticks =
            concat
                [ [tick x top x (top + long), tick x size.height x (size.height - long)]
                | slot <- [0 .. 3]
                , let x = (rowsInset + slot) * rowPitch size.width
                ]
                <> concat
                    [ [tick 0 y long y, tick size.width y (size.width - long) y]
                    | slot <- [0 .. columnSlots - 1]
                    , let y = size.height - columnBottom - (fromIntegral (columnSlots - slot) - 0.5) * keyHeight
                    ]
        long = 14
        tick x y x' y' = Lines [Point{x, y}, Point{x = x', y = y'}] (Stroke white 3)

-- | The EUFD's strip across the top, with CLR at its right end.
strip :: Size -> Color -> [Text] -> Piece
strip size ink advisories =
    Piece
        ( [Box rect 0 (Just black) Nothing]
            <> [label ink Point{x = edgeMargin, y = first + n * rowHeight} line | (n, line) <- zip [0 ..] advisories]
            <> [ label ink Point{x = clearAt, y = (high - rowHeight) / 2} clear
                 -- It isn't at a button, so a chevron says that it can be pressed.
               , Lines
                    [ Point{x = clearAt - boxMargin, y = high / 2 - 7}
                    , Point{x = clearAt - boxMargin - 6, y = high / 2}
                    , Point{x = clearAt - boxMargin, y = high / 2 + 7}
                    ]
                    (Stroke ink 1.5)
               ]
        )
        [(rect, Dead), (Rect{left = size.width - 88, top = 0, right = size.width, bottom = high}, ClearAdvisories)]
    where
        lines' = fromIntegral (length advisories) * rowHeight
        high = max keyHeight (lines' + 2 * edgeMargin)
        first = (high - lines') / 2
        rect = Rect{left = 0, top = 0, right = size.width, bottom = high}
        clear = "CLR"
        clearAt = size.width - edgeMargin - textInset - textWidth clear

-- | The LICENSE page, over the whole display but for the bottom row.
licenses :: Size -> Color -> [Credit] -> Double -> Piece
licenses size ink credits scrolled =
    Piece
        [ Box whole 0 (Just black) Nothing
        , Box window 8 (Just black) (Just (Stroke ink boxWidth))
        , Inside
            view
            [ Words Point{x, y} letterSize ink Nothing line
            | (y', line) <- creditLines credits view
            , let y = view.top + y' - scrolled
                  x = view.left + if line == title then (view.right - view.left - textWidth line) / 2 else 0
            , y + rowHeight > view.top
            , y < view.bottom
            ]
        ]
        [(whole, Dead), (window, Scroll)]
    where
        whole = Rect{left = 0, top = 0, right = size.width, bottom = size.height}
        window = licenseWindow size
        view = licenseView size

title :: Text
title = "LICENSES"

-- | From the top row to the bottom row.
licenseWindow :: Size -> Rect
licenseWindow size =
    Rect
        { left = edgeMargin
        , top = max 0 (size.height - topRowBottom - keyHeight)
        , right = size.width - edgeMargin
        , bottom = size.height - keyHeight
        }

-- | Where in the window its text shows.
licenseView :: Size -> Rect
licenseView size =
    Rect
        { left = window.left + boxWidth + 3
        , top = window.top + boxWidth + pad
        , right = window.right - boxWidth - 3
        , bottom = window.bottom - boxWidth - pad
        }
    where
        window = licenseWindow size
        -- The room that a line has under its baseline.
        pad = lineHeight letterSize - lineAscent letterSize

-- | The lines of the LICENSE page, each with how far down it is.
creditLines :: [Credit] -> Rect -> [(Double, Text)]
creditLines credits view = (0, title) : go rowHeight credits
    where
        go _ [] = []
        go from (credit : rest) =
            zip (iterate (+ rowHeight) top) texts <> go (top + rowHeight * fromIntegral (length texts)) rest
            where
                top = from + 12
                texts =
                    concatMap
                        (wrapped (floor ((view.right - view.left) / letterWidth letterSize)))
                        [credit.use, credit.owner, credit.license, credit.url]

-- | How far these licenses can be scrolled on a display of this size.
scrollEnd :: Size -> [Credit] -> Double
scrollEnd size credits = max 0 (maximum (fst <$> creditLines credits view) + rowHeight - (view.bottom - view.top))
    where
        view = licenseView size

-- | A text in lines of at most so many characters, broken at spaces, or in a
-- word that is longer than a line.
wrapped :: Int -> Text -> [Text]
wrapped most text
    | most <= 0 = [text]
    | otherwise = go [] (concatMap (Text.chunksOf most) (Text.words text))
    where
        go line [] = [Text.unwords (reverse line) | not (null line)]
        go line (word : rest)
            | null line || Text.length (Text.unwords (reverse (word : line))) <= most = go (word : line) rest
            | otherwise = Text.unwords (reverse line) : go [word] rest
