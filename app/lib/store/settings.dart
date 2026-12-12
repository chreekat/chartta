/// The settings and app state the app saves, as stored settings' values.
/// Pure Dart.
library;

import 'dart:convert';

import '../geo/geo.dart';
import '../map/brightness.dart';
import '../modes/mode.dart';
import '../routes/navigation.dart';
import '../routes/route.dart';

/// A setting as read from the store.
sealed class Stored<T> {
  const Stored();
}

/// Nothing stored: the app's default holds, and the app may change it.
final class Absent<T> extends Stored<T> {
  const Absent();

  @override
  bool operator ==(Object other) => other is Absent<T>;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'Absent()';
}

/// A value this build understands, which the app may change.
final class Known<T> extends Stored<T> {
  const Known(this.value);

  final T value;

  @override
  bool operator ==(Object other) => other is Known<T> && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'Known($value)';
}

/// A value this build does not understand, likely a newer build's: the
/// app leaves it alone, doing without what it sets.
final class NotUnderstood<T> extends Stored<T> {
  const NotUnderstood();

  @override
  bool operator ==(Object other) => other is NotUnderstood<T>;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'NotUnderstood()';
}

/// The map's camera as saved: what its center is, how far in it is
/// zoomed, as MapLibre's zoom level, and which way it faces, in degrees
/// clockwise from north.
typedef Camera = ({Place center, double zoom, double bearing});

/// What the app saves beyond its navigation data, as read.
typedef Settings = ({
  Stored<double> hue,
  Stored<double> brightness,
  Stored<MapOrientation> orientation,
  Stored<Centering> centering,
  Stored<PresentPosition> presentPosition,
  Stored<WaypointData> waypointData,
  Stored<Bezel> bezel,
  Stored<Grid> grid,
  Stored<InactiveRoutes> inactiveRoutes,
  Stored<Camera> camera,
  Stored<int> currentRoute,
  Stored<Navigation> navigation,
});

// The stored names of the options' values, fixed whatever the code calls
// them.
const _orientations = {
  'north-up': MapOrientation.northUp,
  'free': MapOrientation.free,
};
const _centerings = {'free': Centering.free, 'following': Centering.following};
const _presentPositions = {
  'shown': PresentPosition.shown,
  'hidden': PresentPosition.hidden,
};
const _waypointData = {
  'shown': WaypointData.shown,
  'hidden': WaypointData.hidden,
};
const _bezels = {'shown': Bezel.shown, 'hidden': Bezel.hidden};
const _grids = {'shown': Grid.shown, 'hidden': Grid.hidden};
const _inactiveRoutes = {
  'shown': InactiveRoutes.shown,
  'hidden': InactiveRoutes.hidden,
};

/// The settings among [stored]; keys this build does not know are
/// ignored.
Settings settingsFrom(Map<String, Object?> stored) => (
  hue: _read(stored, 'hue', (value) {
    if (value case final num hue when hue >= 0 && hue < 360) {
      return hue.toDouble();
    }
    return null;
  }),
  brightness: _read(stored, 'brightness', (value) {
    if (value case final num b when b >= minBrightness && b <= 1) {
      return b.toDouble();
    }
    return null;
  }),
  orientation: _read(stored, 'orientation', _choice(_orientations)),
  centering: _read(stored, 'centering', _choice(_centerings)),
  presentPosition: _read(stored, 'presentPosition', _choice(_presentPositions)),
  waypointData: _read(stored, 'waypointData', _choice(_waypointData)),
  bezel: _read(stored, 'bezel', _choice(_bezels)),
  grid: _read(stored, 'grid', _choice(_grids)),
  inactiveRoutes: _read(stored, 'inactiveRoutes', _choice(_inactiveRoutes)),
  camera: _read(stored, 'camera', _camera),
  currentRoute: _read(stored, 'currentRoute', (value) {
    final index = routeNames.indexOf(value is String ? value : '');
    return index < 0 ? null : index;
  }),
  navigation: _read(stored, 'navigation', _navigation),
);

/// A stored navigation: the leg, and the direct route's waypoint and the
/// origin, each none when null or absent.
Navigation? _navigation(Object? value) {
  if (value case {'leg': final int leg} when leg >= 0) {
    final direct = value['direct'];
    if (direct != null && direct is! int) return null;
    final origin = switch (value['origin']) {
      null => (null,),
      {'lat': final num lat, 'lon': final num lon}
          when lat.abs() <= 90 && lon.abs() <= 180 =>
        (Place(lat: lat.toDouble(), lon: lon.toDouble()),),
      _ => null,
    };
    if (origin == null) return null;
    return Navigation(leg: leg, direct: direct as int?, origin: origin.$1);
  }
  return null;
}

/// The option among [names] a stored value names.
T? Function(Object? value) _choice<T>(Map<String, T> names) =>
    (value) => value is String ? names[value] : null;

/// [names]' name for [option].
String _name<T>(Map<String, T> names, T option) =>
    names.entries.firstWhere((e) => e.value == option).key;

/// A stored camera: its center and zoom, and its bearing, north when
/// absent.
Camera? _camera(Object? value) {
  if (value
      case {'lat': final num lat, 'lon': final num lon, 'zoom': final num zoom}
      when lat.abs() <= 90 && lon.abs() <= 180 && zoom >= 0 && zoom <= 25) {
    final bearing = switch (value['bearing']) {
      null => 0.0,
      final num b when b.isFinite => b.toDouble(),
      _ => null,
    };
    if (bearing == null) return null;
    return (
      center: Place(lat: lat.toDouble(), lon: lon.toDouble()),
      zoom: zoom.toDouble(),
      bearing: bearing,
    );
  }
  return null;
}

/// The setting under [key] in [stored], [decode]d, or null where it does
/// not understand the value.
Stored<T> _read<T extends Object>(
  Map<String, Object?> stored,
  String key,
  T? Function(Object? value) decode,
) {
  if (!stored.containsKey(key)) return Absent<T>();
  return switch (decode(stored[key])) {
    final value? => Known(value),
    null => NotUnderstood<T>(),
  };
}

/// The setting [stored]'s value where it is known, else [fallback].
T valueOr<T>(Stored<T> stored, T fallback) => switch (stored) {
  Known(:final value) => value,
  Absent() || NotUnderstood() => fallback,
};

/// The map page the app opens on: the main page, with its options as
/// [settings] has them, and their defaults where it has none.
MapMode startingMap(Settings settings) {
  const fresh = MapMode();
  return MapMode(
    orientation: valueOr(settings.orientation, fresh.orientation),
    centering: valueOr(settings.centering, fresh.centering),
    presentPosition: valueOr(settings.presentPosition, fresh.presentPosition),
    waypointData: valueOr(settings.waypointData, fresh.waypointData),
    bezel: valueOr(settings.bezel, fresh.bezel),
    grid: valueOr(settings.grid, fresh.grid),
    inactiveRoutes: valueOr(settings.inactiveRoutes, fresh.inactiveRoutes),
  );
}

/// The actions that would change a setting [settings] holds in a form
/// this build does not understand. The camera has none: the map moves
/// anyway, and the camera is just not saved.
Set<Action> offLimitsOf(Settings settings) => {
  for (final (stored, action) in [
    (settings.hue, Action.openHueMenu),
    (settings.brightness, Action.openBrightnessMenu),
    (settings.orientation, Action.toggleNorthUp),
    (settings.centering, Action.toggleCenter),
    (settings.presentPosition, Action.togglePresentPosition),
    (settings.waypointData, Action.toggleWaypointData),
    (settings.bezel, Action.toggleBezel),
    (settings.grid, Action.toggleGrid),
    (settings.inactiveRoutes, Action.toggleInactiveRoutes),
  ])
    if (stored is NotUnderstood) action,
};

/// The app's settings as stored settings' values: the chrome's [hue], the
/// map's [brightness], [map]'s options, the map's [camera], once known,
/// the [currentRoute]'s place among the routes, and [navigation], what it
/// lacks null.
Map<String, Object?> settingsDoc({
  required double hue,
  required double brightness,
  required MapMode map,
  Camera? camera,
  int currentRoute = 0,
  Navigation navigation = const Navigation(),
}) => {
  'hue': hue,
  'brightness': brightness,
  'orientation': _name(_orientations, map.orientation),
  'centering': _name(_centerings, map.centering),
  'presentPosition': _name(_presentPositions, map.presentPosition),
  'waypointData': _name(_waypointData, map.waypointData),
  'bezel': _name(_bezels, map.bezel),
  'grid': _name(_grids, map.grid),
  'inactiveRoutes': _name(_inactiveRoutes, map.inactiveRoutes),
  if (camera case (:final center, :final zoom, :final bearing))
    'camera': {
      'lat': center.lat,
      'lon': center.lon,
      'zoom': zoom,
      'bearing': bearing % 360,
    },
  'currentRoute': routeNames[currentRoute],
  'navigation': {
    'leg': navigation.leg,
    'direct': navigation.direct,
    'origin': switch (navigation.origin) {
      final origin? => {'lat': origin.lat, 'lon': origin.lon},
      null => null,
    },
  },
};

/// The values in [after] that differ from [before], but none [read] did
/// not understand: what a save writes.
Map<String, Object?> settingsChanged(
  Settings read, {
  required Map<String, Object?> before,
  required Map<String, Object?> after,
}) {
  final asRead = <String, Stored<Object>>{
    'hue': read.hue,
    'brightness': read.brightness,
    'orientation': read.orientation,
    'centering': read.centering,
    'presentPosition': read.presentPosition,
    'waypointData': read.waypointData,
    'bezel': read.bezel,
    'grid': read.grid,
    'inactiveRoutes': read.inactiveRoutes,
    'camera': read.camera,
    'currentRoute': read.currentRoute,
    'navigation': read.navigation,
  };
  return {
    for (final MapEntry(:key, :value) in after.entries)
      if (asRead[key] is! NotUnderstood &&
          jsonEncode(value) != jsonEncode(before[key]))
        key: value,
  };
}
