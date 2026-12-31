-- | The ROUTE sub-page: the current route in a window at the right, and what
-- the keys at the left have a touch of it, or of the map, do to it.
module Chartta.RoutePage
    ( RoutePage (..)
    , Format (..)
    , routePage
    , RouteAction (..)
    , pressRoute
    , tapped
    , entered
    , prompted
    , Window (..)
    , Row (..)
    , window
    , rowsShown
    , lastStart
    )
where

import Data.Map.Strict qualified as Map
import Data.Text (Text)

import Chartta.Camera (Place)
import Chartta.PointPage (Asking (..), Prompt, indexNamed, pointPrompt)
import Chartta.Points (PointType (..), Waypoint (..), indexText, nextIndex)
import Chartta.Routes

data RoutePage = RoutePage
    { format :: Format
    , picked :: Maybe Int
      -- ^ The number of the point under review, or in 'Adding' of the one to be
      -- put into the route.
    }
    deriving (Eq, Show)

data Format
    = Reviewing
    | Adding Asking
    | -- | Each tap puts a point at the route's end.
      Drawing
    | Removing
    | -- | The next point chosen is where navigation goes.
      Directing
    deriving (Eq, Show)

-- | As ROUTE opens it.
routePage :: RoutePage
routePage = RoutePage{format = Reviewing, picked = Nothing}

data RouteAction
    = ToggleAdding
    | -- | POINT> of ADD.
      ToggleNaming
    | ToggleDrawing
    | ToggleRemoving
    | ToggleDirecting
    | -- | The row of the window at this place in the route; the last is END.
      PressRow Int
    deriving (Eq, Ord, Show)

pressRoute :: RouteAction -> (Plan, RoutePage) -> (Plan, RoutePage)
pressRoute action (plan, page) = case (action, page.format) of
    (ToggleAdding, Adding _) -> to Reviewing
    (ToggleAdding, _) -> to (Adding Quiet)
    (ToggleNaming, Adding asking) ->
        (plan, page{format = Adding (case asking of Quiet -> AskingPoint; AskingPoint -> Quiet)})
    (ToggleNaming, _) -> (plan, page)
    (ToggleDrawing, Drawing) -> to Reviewing
    (ToggleDrawing, _) -> (plan, RoutePage{format = Drawing, picked = Nothing})
    (ToggleRemoving, Removing) -> to Reviewing
    (ToggleRemoving, _) -> to Removing
    (ToggleDirecting, Directing) -> to Reviewing
    (ToggleDirecting, _) -> to Directing
    (PressRow place, Adding _)
        | Just index <- page.picked, index `notElem` route -> (insertAt place index plan, page{picked = Nothing})
        | otherwise -> (plan, page)
    (PressRow place, format) -> case drop place route of
        [] -> (plan, page)
        index : _ -> case format of
            Removing -> (removeAt place plan, page)
            Directing -> (headTo place plan, reviewing page)
            _ -> (plan, toggled index page)
    where
        route = theRoute plan.routes
        to format = (plan, inFormat format page)

-- | What was picked stays under review, but isn't what ADD has picked to put
-- into the route, nor the other way around.
inFormat :: Format -> RoutePage -> RoutePage
inFormat format page = RoutePage{format, picked = if adds format || adds page.format then Nothing else page.picked}
    where
        adds = \case Adding _ -> True; _ -> False

reviewing :: RoutePage -> RoutePage
reviewing = inFormat Reviewing

toggled :: Int -> RoutePage -> RoutePage
toggled index page = page{picked = if page.picked == Just index then Nothing else Just index}

-- | What a tap on the map does, given where that is and which point it touches.
tapped :: Place -> Maybe Int -> (Plan, RoutePage) -> (Plan, RoutePage)
tapped place touched (plan, page) = case (page.format, touched) of
    (Drawing, Just index) -> (append index plan, page)
    (Drawing, Nothing) ->
        let index = nextIndex plan.points
            points = Map.insert index Waypoint{place, label = Nothing, kind = Plain} plan.points
         in (append index (withPoints points plan), page)
    (Removing, Just index) -> (removePoint index plan, page)
    (Removing, Nothing) -> (plan, page)
    (Directing, Just index) -> (directTo index plan, reviewing page)
    (Directing, Nothing) -> (plan, page)
    (_, Nothing) -> (plan, page{picked = Nothing})
    (Adding _, Just index)
        | index `elem` route -> (plan, page)
        | otherwise -> (plan, toggled index page)
    (Reviewing, Just index)
        | index `elem` route || plan.navigation.direct == Just index -> (plan, toggled index page)
        | otherwise -> (plan, page)
    where
        route = theRoute plan.routes

prompted :: RoutePage -> Maybe Prompt
prompted page = case page.format of
    Adding AskingPoint -> Just pointPrompt
    _ -> Nothing

-- | The page after a text is entered in the prompt, if it is open.
entered :: Text -> Plan -> RoutePage -> Maybe RoutePage
entered text plan page = case page.format of
    Adding AskingPoint -> Just page{format = Adding Quiet, picked = named}
    _ -> Nothing
    where
        named = case indexNamed plan.points text of
            Just index | index `notElem` theRoute plan.routes -> Just index
            _ -> page.picked

-- | The window on the route, which runs up it to its END.
data Window = Window
    { name :: Text
    , rows :: [Row]
    }
    deriving (Eq, Show)

data Row = Row
    { place :: Int
      -- ^ In the route.
    , text :: Text
    , chosen :: Bool
    , next :: Bool
      -- ^ It is where navigation heads.
    , live :: Bool
      -- ^ It can be pressed.
    }
    deriving (Eq, Show)

-- | With the rows to be seen when it is scrolled by so many.
window :: Double -> Plan -> RoutePage -> Window
window scrolled plan page =
    Window
        { name = plan.routes.current
        , rows = take (rowsShown + 1) (drop (floor scrolled) (zipWith row [0 ..] route <> [end]))
        }
    where
        route = theRoute plan.routes
        row place index =
            Row
                { place
                , text = indexText index
                , chosen = page.picked == Just index
                , next = maybe (place == plan.navigation.leg) (== index) plan.navigation.direct
                , live = True
                }
        end =
            Row
                { place = length route
                , text = "END"
                , chosen = False
                , next = False
                , live = case page of RoutePage{format = Adding _, picked = Just _} -> True; _ -> False
                }

rowsShown :: Int
rowsShown = 4

-- | The first of the rows shown when END is the last.
lastStart :: Plan -> Int
lastStart plan = max 0 (length (theRoute plan.routes) + 1 - rowsShown)
