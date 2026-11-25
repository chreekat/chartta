/// The TSD page model of DESIGN.md as data: which mode the display is in,
/// which soft keys that mode shows, and what a key press does. Pure Dart.
library;

/// How the map is turned.
enum MapOrientation {
  /// North at the top; the map never turns.
  northUp,

  /// Turned by the user, by the rotation gesture.
  free,
}

/// The display's mode (the TSD's page).
sealed class Mode {
  const Mode();
}

/// MAP: look at the map.
final class MapMode extends Mode {
  const MapMode({this.orientation = MapOrientation.northUp});

  final MapOrientation orientation;

  @override
  bool operator ==(Object other) =>
      other is MapMode && other.orientation == orientation;

  @override
  int get hashCode => orientation.hashCode;

  @override
  String toString() => 'MapMode($orientation)';
}

/// What a soft key press sends.
enum Action { toggleNorthUp }

/// What a transition asks the shell to do to the map.
enum Effect {
  /// Turn the map so that north is at the top.
  faceNorth,
}

/// A soft key as a mode shows it: its label and whether it is boxed.
final class SoftKeySpec {
  const SoftKeySpec(this.label, {required this.active});

  final String label;
  final bool active;

  @override
  bool operator ==(Object other) =>
      other is SoftKeySpec && other.label == label && other.active == active;

  @override
  int get hashCode => Object.hash(label, active);

  @override
  String toString() => 'SoftKeySpec($label, active: $active)';
}

/// The right column of [mode], top down; a key's index is its position.
List<SoftKeySpec> softKeys(Mode mode) => switch (mode) {
  MapMode(:final orientation) => [
    SoftKeySpec('N-UP', active: orientation == MapOrientation.northUp),
  ],
};

/// The action of the key at [index] in [softKeys].
Action actionOf(Mode mode, int index) => switch ((mode, index)) {
  (MapMode(), 0) => Action.toggleNorthUp,
  _ => throw ArgumentError('no key $index in $mode'),
};

/// The mode after [action], and what the map must do for it.
(Mode, Effect?) step(Mode mode, Action action) => switch ((mode, action)) {
  (MapMode(orientation: MapOrientation.free), Action.toggleNorthUp) => (
    const MapMode(orientation: MapOrientation.northUp),
    Effect.faceNorth,
  ),
  (MapMode(orientation: MapOrientation.northUp), Action.toggleNorthUp) => (
    const MapMode(orientation: MapOrientation.free),
    null,
  ),
};
