import 'package:maplibre/maplibre.dart';

import '../geo/geo.dart';

/// A place as MapLibre takes it.
extension PlaceOnMap on Place {
  Geographic get geographic => Geographic(lon: lon, lat: lat);
}

/// A place MapLibre gave, as the app keeps it.
extension GeographicAsPlace on Geographic {
  Place get place => Place(lat: lat, lon: lon);
}
