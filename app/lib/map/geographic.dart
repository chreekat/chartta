import 'package:maplibre/maplibre.dart';

import '../geo/geo.dart';

/// A place as MapLibre takes it.
extension LatLonOnMap on LatLon {
  Geographic get geographic => Geographic(lon: lon, lat: lat);
}

/// A place MapLibre gave, as the app keeps it.
extension GeographicAsLatLon on Geographic {
  LatLon get latLon => LatLon(lat: lat, lon: lon);
}
