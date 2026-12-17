module Main (main) where

import Chartta.AdvisoriesTest qualified
import Chartta.Geo.DeclinationTest qualified
import Chartta.GeoTest qualified
import Chartta.Map.BrightnessTest qualified
import Chartta.Map.FitTest qualified
import Chartta.Map.RouteMarksTest qualified
import Chartta.Modes.ModeTest qualified
import Chartta.Points.ReviewTest qualified
import Chartta.Points.WaypointTest qualified
import Chartta.Routes.ClosingTest qualified
import Chartta.Routes.NavigationTest qualified
import Chartta.Routes.RouteTest qualified
import Chartta.SessionTest qualified
import Chartta.Store.NavTest qualified
import Chartta.Store.StoreTest qualified
import Chartta.TrackingTest qualified
import Chartta.Ui.GridTest qualified
import Chartta.Ui.HueTest qualified
import Test.Tasty (defaultMain, testGroup)

main :: IO ()
main =
    defaultMain $
        testGroup
            "chartta-core"
            [ Chartta.AdvisoriesTest.tests
            , Chartta.Geo.DeclinationTest.tests
            , Chartta.GeoTest.tests
            , Chartta.Map.BrightnessTest.tests
            , Chartta.Map.FitTest.tests
            , Chartta.Map.RouteMarksTest.tests
            , Chartta.Modes.ModeTest.tests
            , Chartta.Points.ReviewTest.tests
            , Chartta.Points.WaypointTest.tests
            , Chartta.Routes.ClosingTest.tests
            , Chartta.Routes.NavigationTest.tests
            , Chartta.Routes.RouteTest.tests
            , Chartta.SessionTest.tests
            , Chartta.Store.NavTest.tests
            , Chartta.Store.StoreTest.tests
            , Chartta.TrackingTest.tests
            , Chartta.Ui.GridTest.tests
            , Chartta.Ui.HueTest.tests
            ]
