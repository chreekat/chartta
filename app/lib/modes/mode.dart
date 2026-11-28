/// The TSD page model of DESIGN.md as data: which mode the display is in,
/// which soft keys that mode shows, and what a key press does. Pure Dart.
library;

import 'package:maplibre/maplibre.dart' show Geographic;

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
sealed class SubPage {
  const SubPage();
}

/// The map alone.
final class NoSubPage extends SubPage {
  const NoSubPage();

  @override
  bool operator ==(Object other) => other is NoSubPage;

  @override
  int get hashCode => (NoSubPage).hashCode;

  @override
  String toString() => 'NoSubPage';
}

/// Whether a multi-state key's options are shown.
enum OptionList { closed, open }

/// The POINT sub-page: points on the map.
final class PointSubPage extends SubPage {
  const PointSubPage({this.inputs = OptionList.closed});

  /// The INPUT key's options.
  final OptionList inputs;

  @override
  bool operator ==(Object other) =>
      other is PointSubPage && other.inputs == inputs;

  @override
  int get hashCode => inputs.hashCode;

  @override
  String toString() => 'PointSubPage($inputs)';
}

/// The POINT sub-page in ADD format: adding a waypoint.
final class PointAdd extends SubPage {
  const PointAdd({this.naming});

  /// The index of the waypoint whose free text is being entered, if any.
  final int? naming;

  @override
  bool operator ==(Object other) => other is PointAdd && other.naming == naming;

  @override
  int get hashCode => naming.hashCode;

  @override
  String toString() => 'PointAdd(naming: $naming)';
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
    this.subPage = const NoSubPage(),
    this.input = DropInput.tap,
  });

  final MapOrientation orientation;
  final Centering centering;
  final SubPage subPage;
  final DropInput input;

  MapMode copyWith({
    MapOrientation? orientation,
    Centering? centering,
    SubPage? subPage,
    DropInput? input,
  }) => MapMode(
    orientation: orientation ?? this.orientation,
    centering: centering ?? this.centering,
    subPage: subPage ?? this.subPage,
    input: input ?? this.input,
  );

  @override
  bool operator ==(Object other) =>
      other is MapMode &&
      other.orientation == orientation &&
      other.centering == centering &&
      other.subPage == subPage &&
      other.input == input;

  @override
  int get hashCode => Object.hash(orientation, centering, subPage, input);

  @override
  String toString() => 'MapMode($orientation, $centering, $subPage, $input)';
}

/// What a soft key press, or the end of an effect, sends.
enum Action {
  toggleNorthUp,
  centerOnMe,
  togglePoint,
  toggleAdd,
  toggleInputs,
  inputTap,
  inputHold,
  inputCrosshair,
  dropAtCenter,

  /// The search for the position is over, found or not.
  centeringEnded,
}

/// What a transition asks the shell to do to the map.
enum Effect {
  /// Turn the map so that north is at the top.
  faceNorth,

  /// Find the user's position and move the map's center there.
  centerOnPosition,

  /// Drop a waypoint at the map's center.
  dropAtCenter,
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
typedef SoftKeySpec = ({
  String label,

  /// A multi-state key's current option; null for any other key.
  String? value,
  KeyDisplay display,
  Action action,
});

/// A mode's soft keys: the left and right columns top down, and the bottom
/// row ending at the right edge.
typedef SoftKeyLayout = ({
  List<SoftKeySpec> left,
  List<SoftKeySpec> right,
  List<SoftKeySpec> bottom,
});

/// The soft keys of [mode].
SoftKeyLayout softKeys(Mode mode) => switch (mode) {
  MapMode(:final orientation, :final centering, :final subPage, :final input) =>
    (
      left: switch (subPage) {
        NoSubPage() => [],
        PointSubPage(:final inputs) => [
          (
            label: 'ADD',
            value: null,
            display: KeyDisplay.plain,
            action: Action.toggleAdd,
          ),
          ...switch (inputs) {
            OptionList.closed => [
              (
                label: 'INPUT',
                value: _inputLabel(input),
                display: KeyDisplay.plain,
                action: Action.toggleInputs,
              ),
            ],
            OptionList.open => [
              for (final option in DropInput.values)
                (
                  label: _inputLabel(option),
                  value: null,
                  display: option == input
                      ? KeyDisplay.boxed
                      : KeyDisplay.plain,
                  action: _chooseInput(option),
                ),
            ],
          },
        ],
        PointAdd(:final naming) => [
          (
            label: 'ADD',
            value: null,
            display: KeyDisplay.boxed,
            action: Action.toggleAdd,
          ),
          if ((input, naming) case (DropInput.crosshair, null))
            (
              label: 'DROP',
              value: null,
              display: KeyDisplay.plain,
              action: Action.dropAtCenter,
            ),
        ],
      },
      right: [
        (
          label: 'N-UP',
          value: null,
          display: switch (orientation) {
            MapOrientation.northUp => KeyDisplay.boxed,
            MapOrientation.free => KeyDisplay.plain,
          },
          action: Action.toggleNorthUp,
        ),
        (
          label: 'CTR',
          value: null,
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
          value: null,
          display: switch (subPage) {
            NoSubPage() => KeyDisplay.plain,
            PointSubPage() || PointAdd() => KeyDisplay.boxed,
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
  (MapMode(subPage: NoSubPage()) && final map, Action.togglePoint) => (
    map.copyWith(subPage: const PointSubPage()),
    null,
  ),
  (
    MapMode(subPage: PointSubPage() || PointAdd()) && final map,
    Action.togglePoint,
  ) =>
    (map.copyWith(subPage: const NoSubPage()), null),
  (MapMode(subPage: PointSubPage()) && final map, Action.toggleAdd) => (
    map.copyWith(subPage: const PointAdd()),
    null,
  ),
  (MapMode(subPage: PointAdd()) && final map, Action.toggleAdd) => (
    map.copyWith(subPage: const PointSubPage()),
    null,
  ),
  (MapMode(subPage: NoSubPage()), Action.toggleAdd) => (mode, null),
  (
    MapMode(input: DropInput.crosshair, subPage: PointAdd(naming: null)),
    Action.dropAtCenter,
  ) =>
    (mode, Effect.dropAtCenter),
  (MapMode(), Action.dropAtCenter) => (mode, null),
  (
    MapMode(subPage: PointSubPage(inputs: OptionList.closed)) && final map,
    Action.toggleInputs,
  ) =>
    (map.copyWith(subPage: const PointSubPage(inputs: OptionList.open)), null),
  (
    MapMode(subPage: PointSubPage(inputs: OptionList.open)) && final map,
    Action.inputTap || Action.inputHold || Action.inputCrosshair,
  ) =>
    (
      map.copyWith(
        input: switch (action) {
          Action.inputHold => DropInput.hold,
          Action.inputCrosshair => DropInput.crosshair,
          _ => DropInput.tap,
        },
        subPage: const PointSubPage(),
      ),
      null,
    ),
  (
    MapMode(),
    Action.toggleInputs ||
        Action.inputTap ||
        Action.inputHold ||
        Action.inputCrosshair,
  ) =>
    (mode, null),
  (final MapMode map, Action.centeringEnded) => (
    map.copyWith(centering: Centering.idle),
    null,
  ),
};

/// The action to send once [effect] has been performed, if any.
Action? after(Effect effect) => switch (effect) {
  Effect.faceNorth => null,
  Effect.centerOnPosition => Action.centeringEnded,
  Effect.dropAtCenter => null,
};

/// What the status window shows.
sealed class Status {
  const Status();
}

/// A line of text.
final class StatusLine extends Status {
  const StatusLine(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is StatusLine && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'StatusLine($text)';
}

/// The prompt for the free text of the waypoint called [ident].
final class FreeTextPrompt extends Status {
  const FreeTextPrompt({required this.ident});

  final String ident;

  @override
  bool operator ==(Object other) =>
      other is FreeTextPrompt && other.ident == ident;

  @override
  int get hashCode => ident.hashCode;

  @override
  String toString() => 'FreeTextPrompt($ident)';
}

/// The status window in [mode], given the [waypoints] on the map; null when
/// the window is not shown.
Status? status(Mode mode, List<Waypoint> waypoints) => switch (mode) {
  MapMode(subPage: PointAdd(naming: final index?)) => FreeTextPrompt(
    ident: identOf(index),
  ),
  MapMode(subPage: PointAdd(naming: null)) => StatusLine(nextIdent(waypoints)),
  MapMode(subPage: NoSubPage() || PointSubPage()) => null,
};

/// How the user drops a waypoint on the map.
enum DropInput {
  /// A tap, where it touched.
  tap,

  /// A long press, where it touched.
  hold,

  /// A key, at the crosshair in the map's center.
  crosshair,
}

String _inputLabel(DropInput input) => switch (input) {
  DropInput.tap => 'TAP',
  DropInput.hold => 'HOLD',
  DropInput.crosshair => 'XHAIR',
};

Action _chooseInput(DropInput input) => switch (input) {
  DropInput.tap => Action.inputTap,
  DropInput.hold => Action.inputHold,
  DropInput.crosshair => Action.inputCrosshair,
};

/// The input that drops a waypoint in [mode], if one is armed.
DropInput? armedDrop(Mode mode) => switch (mode) {
  MapMode(subPage: PointAdd(naming: null), :final input) => input,
  MapMode(subPage: PointAdd(naming: int())) => null,
  MapMode(subPage: NoSubPage() || PointSubPage()) => null,
};

/// [waypoints] with a new one at [position], and [mode] prompting for its
/// free text.
(Mode, List<Waypoint>) drop(
  Mode mode,
  List<Waypoint> waypoints,
  Geographic position,
) => switch (mode) {
  final MapMode map => (
    map.copyWith(subPage: PointAdd(naming: nextIndex(waypoints))),
    addWaypoint(waypoints, position),
  ),
};

/// [waypoints] with the prompted-for waypoint called [text], and [mode]
/// out of ADD format: the waypoint is added.
(Mode, List<Waypoint>) enterFreeText(
  Mode mode,
  List<Waypoint> waypoints,
  String text,
) => switch (mode) {
  MapMode(subPage: PointAdd(naming: final index?)) && final map => (
    map.copyWith(subPage: const PointSubPage()),
    nameWaypoint(waypoints, index, text),
  ),
  _ => (mode, waypoints),
};
