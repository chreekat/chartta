-- | Whose the app is, and the data and lettering it shows, and under which
-- licenses.
module Chartta.Credits (Credit (..), credits) where

import Data.Text (Text)

-- | A work in the app: what the app takes from it, whose it is, its license,
-- and where to read more.
data Credit = Credit{use, owner, license, url :: Text}
    deriving (Eq, Show)

-- | The app itself, then every work it may show, whichever sheets the phone
-- has.
credits :: [Credit]
credits =
    [ Credit
        "CHARTTA"
        "© 2026 Bryan Richter."
        "GNU Affero General Public License 3.0"
        "github.com/chreekat/chartta"
    , Credit
        "MAP, OVERVIEW AND OUTSIDE FINLAND"
        "© OpenStreetMap contributors. Tiles by Protomaps."
        "Open Database License (ODbL) 1.0"
        "openstreetmap.org/copyright"
    , Credit
        "LAND COVER ON THAT MAP"
        "© ESA WorldCover project 2020. Contains modified Copernicus Sentinel data (2020) processed by ESA WorldCover \
        \consortium. Simplified by Overture Maps and Protomaps."
        ccBy
        ccByUrl
    , Credit
        "MAP, FINLAND"
        "Contains data from the National Land Survey of Finland (Maanmittauslaitos), Topographic map series."
        ccBy
        ccByUrl
    , Credit
        "ELEVATION TILES"
        "© Mapterhorn, from the terrain models below among others."
        "Each source under its own license"
        "mapterhorn.com/attribution"
    , Credit
        "ELEVATION, FINLAND"
        "Contains data from the National Land Survey of Finland, Elevation model 2 m, 2025."
        ccBy
        ccByUrl
    , Credit
        "ELEVATION, ENGLAND"
        ("© Environment Agency, LIDAR Composite Digital Terrain Model 1 m. " <> ogl)
        oglName
        oglUrl
    , Credit
        "ELEVATION, WALES"
        ("Welsh Government and Natural Resources Wales, DTM 1 m. " <> ogl)
        oglName
        oglUrl
    , Credit
        "ELEVATION, SCOTLAND"
        ("Scottish Government, LiDAR for Scotland Phase 1. " <> ogl)
        oglName
        oglUrl
    , Credit
        "ELEVATION, PORTUGAL"
        "Direção-Geral do Território, Digital Elevation Models of mainland Portugal."
        ccBy
        ccByUrl
    , Credit
        "ELEVATION, ELSEWHERE"
        "Copernicus GLO-30: © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under \
        \COPERNICUS by the European Union and ESA; all rights reserved."
        "Copernicus full, free and open license"
        "dataspace.copernicus.eu"
    , Credit
        "MAP LETTERING"
        "Noto Sans, © 2022 The Noto Project Authors."
        "SIL Open Font License 1.1"
        "scripts.sil.org/OFL"
    ]
    where
        ccBy = "Creative Commons Attribution 4.0 International (CC BY 4.0)"
        ccByUrl = "creativecommons.org/licenses/by/4.0"
        oglName = "Open Government Licence v3.0"
        oglUrl = "nationalarchives.gov.uk/doc/open-government-licence/version/3"
        -- The statement that the license asks for.
        ogl = "Contains public sector information licensed under the Open Government Licence v3.0."
