/// The TSD page model of DESIGN.md as data: which mode the display is in,
/// which soft keys that mode shows, and what a key press does. Pure Dart.
library;

import 'package:maplibre/maplibre.dart' show Geographic;

import '../points/review.dart';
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

/// Whether the zoom selection menu is open over the map.
enum ZoomMenu { closed, open }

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

/// The POINT sub-page: points on the map.
final class PointSubPage extends SubPage {
  const PointSubPage({this.reviewing});

  /// The index of the waypoint under review, if any.
  final int? reviewing;

  @override
  bool operator ==(Object other) =>
      other is PointSubPage && other.reviewing == reviewing;

  @override
  int get hashCode => Object.hash(PointSubPage, reviewing);

  @override
  String toString() => 'PointSubPage(reviewing: $reviewing)';
}

/// The POINT sub-page in DEL format: deleting a waypoint.
final class PointDelete extends SubPage {
  const PointDelete({this.reviewing});

  /// The index of the waypoint under review, the one YES deletes, if any.
  final int? reviewing;

  @override
  bool operator ==(Object other) =>
      other is PointDelete && other.reviewing == reviewing;

  @override
  int get hashCode => Object.hash(PointDelete, reviewing);

  @override
  String toString() => 'PointDelete(reviewing: $reviewing)';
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
    this.zoomMenu = ZoomMenu.closed,
  });

  final MapOrientation orientation;
  final Centering centering;
  final SubPage subPage;
  final ZoomMenu zoomMenu;

  MapMode copyWith({
    MapOrientation? orientation,
    Centering? centering,
    SubPage? subPage,
    ZoomMenu? zoomMenu,
  }) => MapMode(
    orientation: orientation ?? this.orientation,
    centering: centering ?? this.centering,
    subPage: subPage ?? this.subPage,
    zoomMenu: zoomMenu ?? this.zoomMenu,
  );

  @override
  bool operator ==(Object other) =>
      other is MapMode &&
      other.orientation == orientation &&
      other.centering == centering &&
      other.subPage == subPage &&
      other.zoomMenu == zoomMenu;

  @override
  int get hashCode => Object.hash(orientation, centering, subPage, zoomMenu);

  @override
  String toString() => 'MapMode($orientation, $centering, $subPage, $zoomMenu)';
}

/// What a soft key press, or the end of an effect, sends.
enum Action {
  toggleNorthUp,
  centerOnMe,
  togglePoint,
  toggleAdd,
  openDelete,

  /// NO in the DEL format's menu.
  abortDelete,
  openZoomMenu,

  /// A tap in the open selection menu.
  closeMenu,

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
/// What pressing a key shows.
enum Opens {
  /// Nothing new: the key commands an action or sets an option.
  nothing,

  /// A sub-page.
  subPage,
}

typedef SoftKeySpec = ({
  String label,
  Opens opens,
  KeyDisplay display,
  Action action,
});

/// A mode's soft keys: the left and right columns' slots top down, null
/// where a slot is empty, and the bottom row ending at the right edge.
typedef SoftKeyLayout = ({
  List<SoftKeySpec?> left,
  List<SoftKeySpec?> right,
  List<SoftKeySpec> bottom,
});

/// The soft keys of [mode].
SoftKeyLayout softKeys(Mode mode) => switch (mode) {
  MapMode(
    :final orientation,
    :final centering,
    :final subPage,
    :final zoomMenu,
  ) =>
    (
      left: switch (subPage) {
        NoSubPage() || PointDelete() => [],
        PointSubPage() => [
          (
            label: 'ADD',
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.toggleAdd,
          ),
          null,
          null,
          (
            label: 'DEL',
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.openDelete,
          ),
        ],
        PointAdd() => [
          (
            label: 'ADD',
            opens: Opens.nothing,
            display: KeyDisplay.boxed,
            action: Action.toggleAdd,
          ),
        ],
      },
      right: switch (zoomMenu) {
        ZoomMenu.open => [],
        ZoomMenu.closed => [
          (
            label: 'N-UP',
            opens: Opens.nothing,
            display: switch (orientation) {
              MapOrientation.northUp => KeyDisplay.boxed,
              MapOrientation.free => KeyDisplay.plain,
            },
            action: Action.toggleNorthUp,
          ),
          (
            label: 'CTR',
            opens: Opens.nothing,
            display: switch (centering) {
              Centering.idle => KeyDisplay.plain,
              Centering.seeking => KeyDisplay.inverse,
            },
            action: Action.centerOnMe,
          ),
          (
            label: 'ZOOM',
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.openZoomMenu,
          ),
        ],
      },
      bottom: [
        (
          label: 'POINT',
          opens: Opens.subPage,
          display: switch (subPage) {
            NoSubPage() => KeyDisplay.plain,
            PointSubPage() || PointAdd() || PointDelete() => KeyDisplay.boxed,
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
    MapMode(subPage: PointSubPage() || PointAdd() || PointDelete()) &&
        final map,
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
  (MapMode(subPage: NoSubPage() || PointDelete()), Action.toggleAdd) => (
    mode,
    null,
  ),
  (
    MapMode(subPage: PointSubPage(:final reviewing)) && final map,
    Action.openDelete,
  ) =>
    (map.copyWith(subPage: PointDelete(reviewing: reviewing)), null),
  (
    MapMode(subPage: PointDelete(:final reviewing)) && final map,
    Action.abortDelete,
  ) =>
    (map.copyWith(subPage: PointSubPage(reviewing: reviewing)), null),
  (
    MapMode(subPage: NoSubPage() || PointAdd() || PointDelete()),
    Action.openDelete,
  ) =>
    (mode, null),
  (
    MapMode(subPage: NoSubPage() || PointAdd() || PointSubPage()),
    Action.abortDelete,
  ) =>
    (mode, null),
  (final MapMode map, Action.openZoomMenu) => (
    map.copyWith(zoomMenu: ZoomMenu.open),
    null,
  ),
  (MapMode(zoomMenu: ZoomMenu.open) && final map, Action.closeMenu) => (
    map.copyWith(zoomMenu: ZoomMenu.closed),
    null,
  ),
  (MapMode(zoomMenu: ZoomMenu.closed), Action.closeMenu) => (mode, null),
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

/// The status window in [mode], given the [waypoints] on the map and the
/// phone's position [here], if known; null when the window is not shown.
Status? status(Mode mode, List<Waypoint> waypoints, {Geographic? here}) =>
    switch (mode) {
      MapMode(
        subPage: PointSubPage(reviewing: final index?) ||
            PointDelete(reviewing: final index?),
      ) =>
        switch (waypoints.where((w) => w.index == index).firstOrNull) {
          final waypoint? => StatusLine(
            reviewLines(waypoint, here: here).join('\n'),
          ),
          null => null,
        },
      MapMode(subPage: PointAdd(naming: final index?)) => FreeTextPrompt(
        ident: identOf(index),
      ),
      MapMode(subPage: PointAdd(naming: null)) => StatusLine(
        nextIdent(waypoints),
      ),
      MapMode(
        subPage: NoSubPage() ||
            PointSubPage(reviewing: null) ||
            PointDelete(reviewing: null),
      ) =>
        null,
    };

/// What a tap on the map does.
enum MapTap {
  /// Drops a waypoint where it touched.
  dropWaypoint,

  /// Reviews the waypoint it touched; stops reviewing when it touches none.
  reviewWaypoint,
}

/// What a tap on the map does in [mode], if anything.
MapTap? mapTap(Mode mode) => switch (mode) {
  MapMode(subPage: PointAdd(naming: null)) => MapTap.dropWaypoint,
  MapMode(subPage: PointAdd(naming: int())) => null,
  MapMode(subPage: PointSubPage() || PointDelete()) => MapTap.reviewWaypoint,
  MapMode(subPage: NoSubPage()) => null,
};

/// [mode] after a tap on the waypoint at [index], or clear of every
/// waypoint when null: reviewing it, or none if it was already under review.
Mode review(Mode mode, int? index) {
  int? next(int? reviewing) => index == reviewing ? null : index;
  return switch (mode) {
    MapMode(subPage: PointSubPage(:final reviewing)) && final map =>
      map.copyWith(subPage: PointSubPage(reviewing: next(reviewing))),
    MapMode(subPage: PointDelete(:final reviewing)) && final map =>
      map.copyWith(subPage: PointDelete(reviewing: next(reviewing))),
    _ => mode,
  };
}

/// The index of the waypoint under review in [mode], if any.
int? reviewed(Mode mode) => switch (mode) {
  MapMode(
    subPage: PointSubPage(:final reviewing) || PointDelete(:final reviewing),
  ) =>
    reviewing,
  _ => null,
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

/// YES in the DEL format: [waypoints] without the reviewed one, and [mode]
/// out of DEL format; nothing changes while none is reviewed.
(Mode, List<Waypoint>) confirmDelete(Mode mode, List<Waypoint> waypoints) =>
    switch (mode) {
      MapMode(subPage: PointDelete(reviewing: final index?)) && final map => (
        map.copyWith(subPage: const PointSubPage()),
        deleteWaypoint(waypoints, index),
      ),
      _ => (mode, waypoints),
    };
