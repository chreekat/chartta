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

/// Whether the display is looking for the user's position to center on.
enum Centering { idle, seeking }

/// The display's mode (the TSD's page).
sealed class Mode {
  const Mode();
}

/// MAP: look at the map.
final class MapMode extends Mode {
  const MapMode({
    this.orientation = MapOrientation.northUp,
    this.centering = Centering.idle,
  });

  final MapOrientation orientation;
  final Centering centering;

  MapMode copyWith({MapOrientation? orientation, Centering? centering}) =>
      MapMode(
        orientation: orientation ?? this.orientation,
        centering: centering ?? this.centering,
      );

  @override
  bool operator ==(Object other) =>
      other is MapMode &&
      other.orientation == orientation &&
      other.centering == centering;

  @override
  int get hashCode => Object.hash(orientation, centering);

  @override
  String toString() => 'MapMode($orientation, $centering)';
}

/// What a soft key press, or the end of an effect, sends.
enum Action {
  toggleNorthUp,
  centerOnMe,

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

/// A soft key as a mode shows it.
final class SoftKeySpec {
  const SoftKeySpec(this.label, this.display);

  final String label;
  final KeyDisplay display;

  @override
  bool operator ==(Object other) =>
      other is SoftKeySpec && other.label == label && other.display == display;

  @override
  int get hashCode => Object.hash(label, display);

  @override
  String toString() => 'SoftKeySpec($label, $display)';
}

/// The right column of [mode], top down; a key's index is its position.
List<SoftKeySpec> softKeys(Mode mode) => switch (mode) {
  MapMode(:final orientation, :final centering) => [
    SoftKeySpec('N-UP', switch (orientation) {
      MapOrientation.northUp => KeyDisplay.boxed,
      MapOrientation.free => KeyDisplay.plain,
    }),
    SoftKeySpec('CTR', switch (centering) {
      Centering.idle => KeyDisplay.plain,
      Centering.seeking => KeyDisplay.inverse,
    }),
  ],
};

/// The action of the key at [index] in [softKeys].
Action actionOf(Mode mode, int index) => switch ((mode, index)) {
  (MapMode(), 0) => Action.toggleNorthUp,
  (MapMode(), 1) => Action.centerOnMe,
  _ => throw ArgumentError('no key $index in $mode'),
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
