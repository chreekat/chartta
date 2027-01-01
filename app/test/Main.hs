module Main (main) where

import Test.Tasty (defaultMain, testGroup)

import ArrivalTest qualified
import CameraTest qualified
import CertificatesTest qualified
import ClosingTest qualified
import DocumentsTest qualified
import DownloadsTest qualified
import ElevationTest qualified
import FetchTest qualified
import HandTest qualified
import ModeTest qualified
import PointMenuTest qualified
import PointPageTest qualified
import PointsTest qualified
import RouteMenuTest qualified
import RoutePageTest qualified
import RoutesTest qualified
import SheetsTest qualified
import ShellTest qualified
import StateTest qualified
import StoreTest qualified
import TilesTest qualified
import TrackingTest qualified

main :: IO ()
main =
    defaultMain $
        testGroup
            "chartta"
            [ ArrivalTest.tests
            , CameraTest.tests
            , CertificatesTest.tests
            , ClosingTest.tests
            , DocumentsTest.tests
            , DownloadsTest.tests
            , ElevationTest.tests
            , FetchTest.tests
            , HandTest.tests
            , ModeTest.tests
            , PointMenuTest.tests
            , PointPageTest.tests
            , PointsTest.tests
            , RouteMenuTest.tests
            , RoutePageTest.tests
            , RoutesTest.tests
            , SheetsTest.tests
            , ShellTest.tests
            , StateTest.tests
            , StoreTest.tests
            , TilesTest.tests
            , TrackingTest.tests
            ]
