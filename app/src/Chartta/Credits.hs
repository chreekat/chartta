-- | Whose the app is, and the data and lettering it shows, and under which
-- licenses.
module Chartta.Credits (Credit (..), Attribution (..), creditsFor) where

import Data.Aeson (FromJSON (..), ToJSON (..), object, withObject, (.:), (.=))
import Data.List (nub)
import Data.Text (Text)
import Data.Text qualified as Text

-- | A work in the app: what the app takes from it, whose it is, its license,
-- and where to read more.
data Credit = Credit{use, owner, license, url :: Text}
    deriving (Eq, Show)

-- | Whose the data of an archive is, as the service that it came from says.
data Attribution = Attribution{owner, license, url :: Text}
    deriving (Eq, Show)

instance FromJSON Attribution where
    parseJSON = withObject "attribution" $ \o -> Attribution <$> o .: "owner" <*> o .: "license" <*> o .: "url"

instance ToJSON Attribution where
    toJSON whose = object ["owner" .= whose.owner, "license" .= whose.license, "url" .= whose.url]

-- | The app itself, then the data it has, given the use of each archive and
-- whose that is, and its lettering. What is there for several uses is credited
-- once. Where an archive doesn't say whose it is, it may be anyone's that it
-- could have come from.
creditsFor :: [(Text, [Attribution])] -> [Credit]
creditsFor archives =
    [ Credit
        "CHARTTA"
        "© 2026 Bryan Richter."
        "GNU Affero General Public License 3.0"
        "github.com/chreekat/chartta"
    ]
        <> [ Credit (Text.intercalate ", " uses) whose.owner whose.license whose.url
           | whose <- nub (concatMap snd archives)
           , let uses = nub [use | (use, all') <- archives, whose `elem` all']
           ]
        <> (if any (null . snd) archives then unsaid else [])
        <> [ Credit
                "MAP LETTERING"
                "Noto Sans, © 2022 The Noto Project Authors."
                "SIL Open Font License 1.1"
                "scripts.sil.org/OFL"
           ]

-- | Every work that a service ever had sheets of without saying so.
unsaid :: [Credit]
unsaid =
    [ Credit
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
    ]
    where
        ccBy = "Creative Commons Attribution 4.0 International (CC BY 4.0)"
        ccByUrl = "creativecommons.org/licenses/by/4.0"
        oglName = "Open Government Licence v3.0"
        oglUrl = "nationalarchives.gov.uk/doc/open-government-licence/version/3"
        -- The statement that the license asks for.
        ogl = "Contains public sector information licensed under the Open Government Licence v3.0."
