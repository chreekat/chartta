module Main (main) where

import Test.Tasty (defaultMain, testGroup)

import CameraTest qualified
import HandTest qualified
import ModeTest qualified
import SheetsTest qualified
import ShellTest qualified
import StateTest qualified
import StoreTest qualified
import TrackingTest qualified

main :: IO ()
main =
    defaultMain $
        testGroup
            "chartta"
            [ CameraTest.tests
            , HandTest.tests
            , ModeTest.tests
            , SheetsTest.tests
            , ShellTest.tests
            , StateTest.tests
            , StoreTest.tests
            , TrackingTest.tests
            ]
