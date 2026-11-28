/// The TSD page model of DESIGN.md as data: which mode the display is in,
/// which soft keys that mode shows, and what a key press does. Pure Dart.
library;

import '../points/waypoint.dart';

/// How the map is turned.
enum MapOrientation {
  /// North at the top; the map never turns.
  northUp,

  /// Turned by the user, by the rotation gesture.
  free,
}

/// Whether the display is looking for the user's position to center on.
enum Centering { idle, seeking }

/// The sub-page shown over the map, as the TSD's bottom-row keys select.
enum SubPage {
  /// The map alone.
  none,

  /// Points on the map.
  point,

  /// The POINT sub-page in ADD format: adding a waypoint.
  pointAdd,
}

/// The display's mode (the TSD's page).
sealed class Mode {
  const Mode();
}

/// MAP: look at the map.
final class MapMode extends Mode {
  const MapMode({
    this.orientation = MapOrientation.northUp,
    this.centering = Centering.idle,
    this.subPage = SubPage.none,
  });

  final MapOrientation orientation;
  final Centering centering;
  final SubPage subPage;

  MapMode copyWith({
    MapOrientation? orientation,
    Centering? centering,
    SubPage? subPage,
  }) => MapMode(
    orientation: orientation ?? this.orientation,
    centering: centering ?? this.centering,
    subPage: subPage ?? this.subPage,
  );

  @override
  bool operator ==(Object other) =>
      other is MapMode &&
      other.orientation == orientation &&
      other.centering == centering &&
      other.subPage == subPage;

  @override
  int get hashCode => Object.hash(orientation, centering, subPage);

  @override
  String toString() => 'MapMode($orientation, $centering, $subPage)';
}

/// What a soft key press, or the end of an effect, sends.
enum Action {
  toggleNorthUp,
  centerOnMe,
  togglePoint,
  toggleAdd,

  /// The search for the position is over, found or not.
  centeringEnded,
}

/// What a transition asks the shell to do to the map.
enum Effect {
  /// Turn the map so that north is at the top.
  faceNorth,

  /// Find the user's position and move the map's center there.
  centerOnPosition,
}

/// How a soft key's label is drawn (DESIGN.md, the model).
enum KeyDisplay {
  plain,

  /// The option is on.
  boxed,

  /// The key's action is running.
  inverse,
}

/// A soft key as a mode shows it, and what pressing it sends.
typedef SoftKeySpec = ({String label, KeyDisplay display, Action action});

/// A mode's soft keys: the left and right columns top down, and the bottom
/// row ending at the right edge.
typedef SoftKeyLayout = ({
  List<SoftKeySpec> left,
  List<SoftKeySpec> right,
  List<SoftKeySpec> bottom,
});

/// The soft keys of [mode].
SoftKeyLayout softKeys(Mode mode) => switch (mode) {
  MapMode(:final orientation, :final centering, :final subPage) => (
    left: switch (subPage) {
      SubPage.none => [],
      SubPage.point || SubPage.pointAdd => [
        (
          label: 'ADD',
          display: subPage == SubPage.pointAdd
              ? KeyDisplay.boxed
              : KeyDisplay.plain,
          action: Action.toggleAdd,
        ),
      ],
    },
    right: [
      (
        label: 'N-UP',
        display: switch (orientation) {
          MapOrientation.northUp => KeyDisplay.boxed,
          MapOrientation.free => KeyDisplay.plain,
        },
        action: Action.toggleNorthUp,
      ),
      (
        label: 'CTR',
        display: switch (centering) {
          Centering.idle => KeyDisplay.plain,
          Centering.seeking => KeyDisplay.inverse,
        },
        action: Action.centerOnMe,
      ),
    ],
    bottom: [
      (
        label: 'POINT',
        display: switch (subPage) {
          SubPage.none => KeyDisplay.plain,
          SubPage.point || SubPage.pointAdd => KeyDisplay.boxed,
        },
        action: Action.togglePoint,
      ),
    ],
  ),
};

/// The mode after [action], and what the map must do for it.
(Mode, Effect?) step(Mode mode, Action action) => switch ((mode, action)) {
  (
    MapMode(orientation: MapOrientation.free) && final map,
    Action.toggleNorthUp,
  ) =>
    (map.copyWith(orientation: MapOrientation.northUp), Effect.faceNorth),
  (
    MapMode(orientation: MapOrientation.northUp) && final map,
    Action.toggleNorthUp,
  ) =>
    (map.copyWith(orientation: MapOrientation.free), null),
  (MapMode(centering: Centering.idle) && final map, Action.centerOnMe) => (
    map.copyWith(centering: Centering.seeking),
    Effect.centerOnPosition,
  ),
  (MapMode(centering: Centering.seeking), Action.centerOnMe) => (mode, null),
  (MapMode(subPage: SubPage.none) && final map, Action.togglePoint) => (
    map.copyWith(subPage: SubPage.point),
    null,
  ),
  (
    MapMode(subPage: SubPage.point || SubPage.pointAdd) && final map,
    Action.togglePoint,
  ) =>
    (map.copyWith(subPage: SubPage.none), null),
  (MapMode(subPage: SubPage.point) && final map, Action.toggleAdd) => (
    map.copyWith(subPage: SubPage.pointAdd),
    null,
  ),
  (MapMode(subPage: SubPage.pointAdd) && final map, Action.toggleAdd) => (
    map.copyWith(subPage: SubPage.point),
    null,
  ),
  (MapMode(subPage: SubPage.none), Action.toggleAdd) => (mode, null),
  (final MapMode map, Action.centeringEnded) => (
    map.copyWith(centering: Centering.idle),
    null,
  ),
};

/// The action to send once [effect] has been performed, if any.
Action? after(Effect effect) => switch (effect) {
  Effect.faceNorth => null,
  Effect.centerOnPosition => Action.centeringEnded,
};

/// The status window's text in [mode], given the [waypoints] on the map;
/// null when the window is not shown.
String? status(Mode mode, List<Waypoint> waypoints) => switch (mode) {
  MapMode(subPage: SubPage.pointAdd) => nextIdent(waypoints),
  MapMode(subPage: SubPage.none || SubPage.point) => null,
};

/// A map gesture that drops a waypoint where it touches.
enum Drop { tap }

/// The gesture that drops a waypoint in [mode], if any.
Drop? armedDrop(Mode mode) => switch (mode) {
  MapMode(subPage: SubPage.pointAdd) => Drop.tap,
  MapMode(subPage: SubPage.none || SubPage.point) => null,
};
