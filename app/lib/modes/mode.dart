/// The TSD page model as data: which mode the display is in,
/// which soft keys that mode shows, and what a key press does. Pure Dart.
library;

import 'dart:math' as math;

import '../tracking/tracking.dart';
import '../geo/geo.dart';

import '../points/review.dart';
import '../points/waypoint.dart';
import '../routes/navigation.dart';
import '../routes/route.dart';

/// How the map is turned.
enum MapOrientation {
  /// North at the top; the map never turns.
  northUp,

  /// Turned by the user, by the rotation gesture.
  free,
}

/// Whether the map follows the phone's position (the crosshairs), as the
/// TSD's center mode keeps the map on the aircraft, or the user moves it
/// freely.
enum Centering { free, following }

/// The selection menu open over a side column, if any.
enum OpenMenu {
  none,

  /// ZOOM's: a drag in it zooms the map.
  zoom,

  /// BRIGHT's: a drag in it sets the map's brightness.
  brightness,

  /// HUE's: a drag in it turns the chrome's hue.
  hue,
}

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
  const PointSubPage({this.reviewing, this.prompt = PointPrompt.none});

  /// The index of the waypoint under review, if any.
  final int? reviewing;
  final PointPrompt prompt;

  @override
  bool operator ==(Object other) =>
      other is PointSubPage &&
      other.reviewing == reviewing &&
      other.prompt == prompt;

  @override
  int get hashCode => Object.hash(PointSubPage, reviewing, prompt);

  @override
  String toString() => 'PointSubPage(reviewing: $reviewing, $prompt)';
}

/// Whether POINT>'s prompt for a point is open.
enum PointPrompt { none, point }

/// The POINT sub-page in DEL format: deleting a waypoint, or with
/// MULTIPLE on, many.
final class PointDelete extends SubPage {
  const PointDelete({
    this.reviewing,
    this.many,
    this.prompt = PointPrompt.none,
  });

  /// The index of the waypoint under review, the one YES deletes, if any.
  final int? reviewing;

  /// The indexes of the waypoints a drag selected, the ones YES deletes,
  /// while MULTIPLE, which the TSD lacks, is on; null while it is off.
  final Set<int>? many;

  /// Whether POINT>'s prompt for the point to delete is open.
  final PointPrompt prompt;

  @override
  bool operator ==(Object other) =>
      other is PointDelete &&
      other.reviewing == reviewing &&
      other.prompt == prompt &&
      switch ((other.many, many)) {
        (null, null) => true,
        (final a?, final b?) => a.length == b.length && a.containsAll(b),
        _ => false,
      };

  @override
  int get hashCode => Object.hash(
    PointDelete,
    reviewing,
    many == null ? null : Object.hashAllUnordered(many!),
    prompt,
  );

  @override
  String toString() =>
      'PointDelete(reviewing: $reviewing, many: $many, $prompt)';
}

/// The POINT sub-page in ADD format: adding a waypoint.
final class PointAdd extends SubPage {
  const PointAdd({
    this.naming,
    this.keyed,
    this.field = PointField.type,
    this.reviewed,
  });

  /// The index of the waypoint dropped and being described, if any.
  final int? naming;

  /// What TYPE> has been told so far of a waypoint not yet made, if it is
  /// being keyed in.
  final PointDraft? keyed;

  /// What of [naming] or [keyed] is being prompted for.
  final PointField field;

  /// The index of the waypoint under review when ADD format opened, if any.
  final int? reviewed;

  @override
  bool operator ==(Object other) =>
      other is PointAdd &&
      other.naming == naming &&
      other.keyed == keyed &&
      other.field == field &&
      other.reviewed == reviewed;

  @override
  int get hashCode => Object.hash(naming, keyed, field, reviewed);

  @override
  String toString() =>
      'PointAdd(naming: $naming, keyed: $keyed, $field, reviewed: $reviewed)';
}

/// A waypoint's type and label, keyed in before its place.
typedef PointDraft = ({PointType type, String label});

/// What of a point a prompt asks for, in the order asked.
enum PointField { type, label, place }

/// The POINT sub-page in EDIT format: changing a waypoint's type and
/// label. The TSD's edits the label, coordinates and altitude, never the
/// type.
final class PointEdit extends SubPage {
  const PointEdit({this.reviewing, this.field});

  /// The index of the waypoint under review, the one TYPE> edits, if any.
  final int? reviewing;

  /// What of [reviewing] is being prompted for, if anything.
  final PointField? field;

  @override
  bool operator ==(Object other) =>
      other is PointEdit &&
      other.reviewing == reviewing &&
      other.field == field;

  @override
  int get hashCode => Object.hash(PointEdit, reviewing, field);

  @override
  String toString() => 'PointEdit(reviewing: $reviewing, $field)';
}

/// The SHOW sub-page: what the map shows.
final class ShowSubPage extends SubPage {
  const ShowSubPage();

  @override
  bool operator ==(Object other) => other is ShowSubPage;

  @override
  int get hashCode => (ShowSubPage).hashCode;

  @override
  String toString() => 'ShowSubPage';
}

/// What the UTIL sub-page's left keys have it doing.
enum UtilFormat {
  plain,

  /// DELETE MAPS: asking whether to.
  deleteMaps,
}

/// The UTIL sub-page: the app's licenses, the maps on the phone, and tools
/// for its development.
final class UtilSubPage extends SubPage {
  const UtilSubPage({this.format = UtilFormat.plain});

  final UtilFormat format;

  @override
  bool operator ==(Object other) =>
      other is UtilSubPage && other.format == format;

  @override
  int get hashCode => Object.hash(UtilSubPage, format);

  @override
  String toString() => 'UtilSubPage($format)';
}

/// What the ROUTE sub-page's left keys have it doing.
enum RouteFormat {
  /// Reviewing the route.
  plain,

  /// ADD: putting waypoints into the route.
  add,

  /// DRAW: putting points on the route's end, one per tap.
  draw,

  /// DEL: taking points out of the route.
  delete,

  /// DIR: setting a direct route to a point.
  direct,
}

/// The ROUTE sub-page: the route.
final class RouteSubPage extends SubPage {
  const RouteSubPage({
    this.format = RouteFormat.plain,
    this.reviewing,
    this.scroll = 0,
    this.prompt = PointPrompt.none,
  });

  final RouteFormat format;

  /// The index of the waypoint under review, if any; in ADD format, of the
  /// one chosen to add, unreviewed.
  final int? reviewing;

  /// How many entries the route window is scrolled past, from the route's
  /// start; see [routeWindow].
  final int scroll;

  /// Whether ADD format's POINT> prompt for a point to add is open.
  final PointPrompt prompt;

  /// This page in [format], its prompt closed and its review kept, but
  /// never into or out of ADD format, which chooses only points off the
  /// route.
  RouteSubPage _inFormat(RouteFormat format) => RouteSubPage(
    format: format,
    reviewing: format == RouteFormat.add || this.format == RouteFormat.add
        ? null
        : reviewing,
    scroll: scroll,
  );

  RouteSubPage copyWith({int? scroll}) => RouteSubPage(
    format: format,
    reviewing: reviewing,
    scroll: scroll ?? this.scroll,
    prompt: prompt,
  );

  @override
  bool operator ==(Object other) =>
      other is RouteSubPage &&
      other.format == format &&
      other.reviewing == reviewing &&
      other.scroll == scroll &&
      other.prompt == prompt;

  @override
  int get hashCode => Object.hash(format, reviewing, scroll, prompt);

  @override
  String toString() =>
      'RouteSubPage($format, reviewing: $reviewing, scroll: $scroll, '
      '$prompt)';
}

/// The display's mode (the TSD's page).
sealed class Mode {
  const Mode();
}

/// MAP: look at the map.
final class MapMode extends Mode {
  const MapMode({
    this.orientation = MapOrientation.northUp,
    this.centering = Centering.free,
    this.subPage = const NoSubPage(),
    this.menu = OpenMenu.none,
    this.presentPosition = PresentPosition.hidden,
    this.waypointData = WaypointData.hidden,
    this.bezel = Bezel.shown,
    this.grid = Grid.shown,
    this.contours = Contours.shown,
  });

  final MapOrientation orientation;
  final Centering centering;
  final SubPage subPage;
  final OpenMenu menu;
  final PresentPosition presentPosition;
  final WaypointData waypointData;
  final Bezel bezel;
  final Grid grid;
  final Contours contours;

  MapMode copyWith({
    MapOrientation? orientation,
    Centering? centering,
    SubPage? subPage,
    OpenMenu? menu,
    PresentPosition? presentPosition,
    WaypointData? waypointData,
    Bezel? bezel,
    Grid? grid,
    Contours? contours,
  }) => MapMode(
    orientation: orientation ?? this.orientation,
    centering: centering ?? this.centering,
    subPage: subPage ?? this.subPage,
    menu: menu ?? this.menu,
    presentPosition: presentPosition ?? this.presentPosition,
    waypointData: waypointData ?? this.waypointData,
    bezel: bezel ?? this.bezel,
    grid: grid ?? this.grid,
    contours: contours ?? this.contours,
  );

  @override
  bool operator ==(Object other) =>
      other is MapMode &&
      other.orientation == orientation &&
      other.centering == centering &&
      other.subPage == subPage &&
      other.menu == menu &&
      other.presentPosition == presentPosition &&
      other.waypointData == waypointData &&
      other.bezel == bezel &&
      other.grid == grid &&
      other.contours == contours;

  @override
  int get hashCode => Object.hash(
    orientation,
    centering,
    subPage,
    menu,
    presentPosition,
    waypointData,
    bezel,
    grid,
    contours,
  );

  @override
  String toString() =>
      'MapMode($orientation, $centering, $subPage, $menu, $presentPosition, '
      '$waypointData, $bezel, $grid, $contours)';
}

/// What a press on a route does in the route menu.
enum RouteSelect {
  /// NEW: makes it the current route.
  newRoute,

  /// DELETE: chooses it for YES to empty.
  delete,
}

/// RTM: the route menu, a page of its own over the [map] it returns to.
final class RouteMenuMode extends Mode {
  const RouteMenuMode({
    required this.map,
    this.select = RouteSelect.newRoute,
    this.scroll = 0,
    this.deleting,
  });

  final MapMode map;
  final RouteSelect select;

  /// How many routes the menu is scrolled past; see [routeMenu].
  final int scroll;

  /// The place of the route chosen in DELETE, awaiting YES or NO.
  final int? deleting;

  RouteMenuMode copyWith({RouteSelect? select, int? scroll, int? deleting}) =>
      RouteMenuMode(
        map: map,
        select: select ?? this.select,
        scroll: scroll ?? this.scroll,
        deleting: deleting ?? this.deleting,
      );

  /// This menu back in NEW, nothing chosen.
  RouteMenuMode get _renewed => RouteMenuMode(map: map, scroll: scroll);

  @override
  bool operator ==(Object other) =>
      other is RouteMenuMode &&
      other.map == map &&
      other.select == select &&
      other.scroll == scroll &&
      other.deleting == deleting;

  @override
  int get hashCode => Object.hash(map, select, scroll, deleting);

  @override
  String toString() =>
      'RouteMenuMode($map, $select, scroll: $scroll, deleting: $deleting)';
}

/// PT MENU: the point menu, a page of its own over the [map] it returns
/// to; the TSD's COORD sub-page, without its acquisition sources, search
/// or other databases.
final class PointMenuMode extends Mode {
  const PointMenuMode({required this.map, this.scroll = 0, this.expanded});

  final MapMode map;

  /// How many waypoints the menu is scrolled past; see [pointMenu].
  final int scroll;

  /// The index of the waypoint whose row is expanded, if any.
  final int? expanded;

  PointMenuMode _scrolled(int scroll) =>
      PointMenuMode(map: map, scroll: scroll, expanded: expanded);

  @override
  bool operator ==(Object other) =>
      other is PointMenuMode &&
      other.map == map &&
      other.scroll == scroll &&
      other.expanded == expanded;

  @override
  int get hashCode => Object.hash(map, scroll, expanded);

  @override
  String toString() =>
      'PointMenuMode($map, scroll: $scroll, expanded: $expanded)';
}

/// LICENSE: the licenses of the app and of what it shows, a page of its
/// own over the [map] it returns to.
final class LicenseMode extends Mode {
  const LicenseMode({required this.map});

  final MapMode map;

  @override
  bool operator ==(Object other) => other is LicenseMode && other.map == map;

  @override
  int get hashCode => map.hashCode;

  @override
  String toString() => 'LicenseMode($map)';
}

/// The map [mode] shows, or returns to.
MapMode mapOf(Mode mode) => switch (mode) {
  final MapMode map => map,
  RouteMenuMode(:final map) ||
  PointMenuMode(:final map) ||
  LicenseMode(:final map) => map,
};

/// Whether the present position window shows (POSITION).
enum PresentPosition { hidden, shown }

/// Whether the waypoint status window shows (SHOW's WAYPOINT DATA).
enum WaypointData { shown, hidden }

/// Whether the bezel's button lines and the control area's frame show
/// (UTIL's FRAME).
enum Bezel { shown, hidden }

/// Whether the grid and its status window show (SHOW's GRID).
enum Grid { shown, hidden }

/// Whether the map's contours show (UTIL's CONTOURS).
enum Contours { shown, hidden }

/// What a soft key press, or the end of an effect, sends.
enum Action {
  toggleNorthUp,

  /// The crosshairs.
  toggleCenter,
  togglePoint,
  toggleAdd,
  openDelete,

  /// NO in the DEL format's menu.
  abortDelete,

  /// MULTIPLE in the DEL format.
  toggleMultipleDelete,
  toggleRoute,

  /// POSITION.
  togglePresentPosition,

  /// SHOW.
  toggleShow,

  /// UTIL.
  toggleUtil,

  /// LICENSE on the UTIL sub-page.
  toggleLicense,

  /// DELETE MAPS on the UTIL sub-page.
  openDeleteMaps,

  /// NO in DELETE MAPS, and YES once it has deleted them.
  closeDeleteMaps,

  /// WAYPOINT DATA on the SHOW sub-page.
  toggleWaypointData,

  /// FRAME on the UTIL sub-page.
  toggleBezel,

  /// CONTOURS on the UTIL sub-page.
  toggleContours,
  toggleGrid,

  /// POINT> on the POINT sub-page.
  togglePointPrompt,

  /// TYPE> in ADD format: keying in a waypoint.
  toggleKeyPoint,

  /// EDIT on the POINT sub-page.
  toggleEdit,

  /// TYPE> in EDIT format.
  editType,

  /// DEL on the ROUTE sub-page.
  toggleRouteDelete,

  /// DRAW on the ROUTE sub-page.
  toggleRouteDraw,

  /// DIR on the ROUTE sub-page.
  toggleRouteDirect,

  /// A swipe down the route window: toward the route's end.
  scrollRouteForward,

  /// A swipe up the route window: toward the route's start.
  scrollRouteBack,

  /// The route window's up arrow: to the next page, toward the END.
  pageRouteForward,

  /// The route window's down arrow: to the previous page.
  pageRouteBack,

  /// RTM on the ROUTE sub-page, and on the route menu.
  toggleRouteMenu,

  /// NEW in the route menu.
  selectNewRoute,

  /// DELETE in the route menu.
  selectDeleteRoute,

  /// NO in the route menu's DELETE.
  abortRouteDelete,

  /// REVERSE ROUTE in the route menu.
  reverseRoute,

  /// A swipe left across the route menu: toward the last route.
  scrollRoutesForward,

  /// A swipe right across the route menu: toward the first route.
  scrollRoutesBack,

  /// The route menu's forward arrow: to the next page.
  pageRoutesForward,

  /// The route menu's back arrow: to the previous page.
  pageRoutesBack,

  /// PT MENU on the POINT sub-page, and on the point menu.
  togglePointMenu,

  /// A swipe up the point menu: toward the last waypoint.
  scrollPointsForward,

  /// A swipe down the point menu: toward the first waypoint.
  scrollPointsBack,

  /// The point menu's forward arrow: to the next page.
  pagePointsForward,

  /// The point menu's back arrow: to the previous page.
  pagePointsBack,
  openZoomMenu,
  openBrightnessMenu,
  openHueMenu,

  /// A tap in the open selection menu.
  closeMenu,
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

  /// The data entry the key opened is running: its value is boxed, the
  /// line under its name, as on the TSD (DCS AH-64D manual, p. 169).
  entering,

  /// The key's action is running.
  inverse,

  /// Boxed at partial intensity: the page the key opens has a page of its
  /// own open over it.
  partial,

  /// Barred beside its label: the key can't be pressed now.
  disabled,
}

/// Whether a label is underlined: the route window's mark for the point
/// navigation heads to.
enum Underline { none, underlined }

/// What pressing a key shows.
enum Opens {
  /// Nothing new: the key commands an action or sets an option.
  nothing,

  /// A sub-page.
  subPage,
}

/// A soft key as a mode shows it, and what pressing it sends.
typedef SoftKeySpec = ({
  String label,
  Opens opens,
  KeyDisplay display,
  Action action,
});

/// A paging key's label, drawn as the MPD's hollow arrow.
const pagingBack = '⇦', pagingForward = '⇨';

/// A paging key's label, drawn as the MPD's hollow arrow pointing up or
/// down.
const pagingUp = '⇧', pagingDown = '⇩';

/// The centering key's label, drawn as crosshairs.
const centerMark = '⌖';

/// The point menu's expand key's label, drawn as a short paging arrow
/// pointing left.
const expandMark = '◁';

/// A mode's soft keys: the left and right columns' slots top down, and
/// the top and bottom rows' four slots left to right; null where a slot
/// is empty.
typedef SoftKeyLayout = ({
  List<SoftKeySpec?> top,
  List<SoftKeySpec?> left,
  List<SoftKeySpec?> right,
  List<SoftKeySpec?> bottom,
});

/// The soft keys of [mode], given the [waypoints], those sending an
/// action in [offLimits] disabled.
SoftKeyLayout softKeys(
  Mode mode, {
  List<Waypoint> waypoints = const [],
  Set<Action> offLimits = const {},
}) => _offLimits(_softKeys(mode, waypoints: waypoints), offLimits);

/// [layout] with each key sending an action in [offLimits] disabled.
SoftKeyLayout _offLimits(SoftKeyLayout layout, Set<Action> offLimits) {
  if (offLimits.isEmpty) return layout;
  List<SoftKeySpec?> keys(List<SoftKeySpec?> row) => [
    for (final key in row)
      if (key != null && offLimits.contains(key.action))
        (
          label: key.label,
          opens: key.opens,
          display: KeyDisplay.disabled,
          action: key.action,
        )
      else
        key,
  ];
  return (
    top: keys(layout.top),
    left: keys(layout.left),
    right: keys(layout.right),
    bottom: keys(layout.bottom),
  );
}

/// POINT>, the reviewed or chosen point under the key's name, as on the
/// TSD; its value boxed while [prompt] is open.
SoftKeySpec _pointKey(int? reviewing, PointPrompt prompt) => (
  label: switch (reviewing) {
    final index? => 'POINT>\n${indexTextOf(index)}',
    null => 'POINT>',
  },
  opens: Opens.nothing,
  display: switch (prompt) {
    PointPrompt.none => KeyDisplay.plain,
    PointPrompt.point => KeyDisplay.entering,
  },
  action: Action.togglePointPrompt,
);

SoftKeyLayout _softKeys(
  Mode mode, {
  List<Waypoint> waypoints = const [],
}) => switch (mode) {
  MapMode(
    :final orientation,
    :final centering,
    :final subPage,
    :final menu,
    :final presentPosition,
    :final waypointData,
    :final bezel,
    :final grid,
    :final contours,
  ) =>
    (
      top: [null, null, null, null],
      left: switch ((menu, subPage)) {
        // The brightness and hue bars take the left column.
        (OpenMenu.brightness || OpenMenu.hue, _) => [],
        (_, PointDelete(:final many, :final prompt, :final reviewing)) => [
          many == null ? _pointKey(reviewing, prompt) : null,
          null,
          null,
          null,
          (
            label: 'MULTIPLE',
            opens: Opens.nothing,
            display: many == null ? KeyDisplay.plain : KeyDisplay.boxed,
            action: Action.toggleMultipleDelete,
          ),
        ],
        (_, _) => [
          switch (subPage) {
            PointSubPage(:final prompt, :final reviewing) ||
            RouteSubPage(
              format: RouteFormat.add,
              :final prompt,
              :final reviewing,
            ) => _pointKey(reviewing, prompt),
            PointEdit(:final reviewing, :final field) => (
              // The reviewed point's type under the key's name.
              label: switch (waypointNumbered(waypoints, reviewing)) {
                final waypoint? => 'TYPE>\n${waypoint.type.text}',
                null => 'TYPE>',
              },
              opens: Opens.nothing,
              display: field == null ? KeyDisplay.plain : KeyDisplay.entering,
              action: Action.editType,
            ),
            PointAdd(naming: int()) || PointDelete() => null,
            PointAdd(:final keyed) => (
              // The type keyed in so far under the key's name.
              label: switch (keyed) {
                (:final type, label: _) => 'TYPE>\n${type.text}',
                null => 'TYPE>',
              },
              opens: Opens.nothing,
              display: keyed == null ? KeyDisplay.plain : KeyDisplay.entering,
              action: Action.toggleKeyPoint,
            ),
            UtilSubPage() => null,
            NoSubPage() || ShowSubPage() || RouteSubPage() => (
              label: 'SHOW',
              opens: Opens.subPage,
              display: switch (subPage) {
                ShowSubPage() => KeyDisplay.boxed,
                _ => KeyDisplay.plain,
              },
              action: Action.toggleShow,
            ),
          },
          ...switch (subPage) {
            NoSubPage() || PointDelete() => [
              (
                label: 'POSITION',
                opens: Opens.nothing,
                display: switch (presentPosition) {
                  PresentPosition.shown => KeyDisplay.boxed,
                  PresentPosition.hidden => KeyDisplay.plain,
                },
                action: Action.togglePresentPosition,
              ),
              null,
              null,
              null,
            ],
            UtilSubPage(:final format) => [
              null,
              switch (format) {
                UtilFormat.plain => (
                  label: 'CONTOURS',
                  opens: Opens.nothing,
                  display: switch (contours) {
                    Contours.shown => KeyDisplay.boxed,
                    Contours.hidden => KeyDisplay.plain,
                  },
                  action: Action.toggleContours,
                ),
                UtilFormat.deleteMaps => null,
              },
              switch (format) {
                UtilFormat.plain => (
                  label: 'DELETE\nMAPS',
                  opens: Opens.nothing,
                  display: KeyDisplay.plain,
                  action: Action.openDeleteMaps,
                ),
                UtilFormat.deleteMaps => null,
              },
              null,
            ],
            ShowSubPage() => [
              (
                label: 'BRIGHT',
                opens: Opens.nothing,
                display: KeyDisplay.plain,
                action: Action.openBrightnessMenu,
              ),
              (
                // The TSD keeps it at T5 of its MAP sub-page.
                label: 'GRID',
                opens: Opens.nothing,
                display: switch (grid) {
                  Grid.shown => KeyDisplay.boxed,
                  Grid.hidden => KeyDisplay.plain,
                },
                action: Action.toggleGrid,
              ),
              (
                label: 'WAYPOINT DATA',
                opens: Opens.nothing,
                display: switch (waypointData) {
                  WaypointData.shown => KeyDisplay.boxed,
                  WaypointData.hidden => KeyDisplay.plain,
                },
                action: Action.toggleWaypointData,
              ),
              (
                label: 'HUE',
                opens: Opens.nothing,
                display: KeyDisplay.plain,
                action: Action.openHueMenu,
              ),
            ],
            RouteSubPage(:final format) => [
              (
                label: 'ADD',
                opens: Opens.nothing,
                display: format == RouteFormat.add
                    ? KeyDisplay.boxed
                    : KeyDisplay.plain,
                action: Action.toggleAdd,
              ),
              (
                label: 'DRAW',
                opens: Opens.nothing,
                display: format == RouteFormat.draw
                    ? KeyDisplay.boxed
                    : KeyDisplay.plain,
                action: Action.toggleRouteDraw,
              ),
              (
                label: 'DEL',
                opens: Opens.nothing,
                display: format == RouteFormat.delete
                    ? KeyDisplay.boxed
                    : KeyDisplay.plain,
                action: Action.toggleRouteDelete,
              ),
              (
                label: 'DIR',
                opens: Opens.nothing,
                display: format == RouteFormat.direct
                    ? KeyDisplay.boxed
                    : KeyDisplay.plain,
                action: Action.toggleRouteDirect,
              ),
            ],
            PointSubPage() => [
              (
                label: 'ADD',
                opens: Opens.nothing,
                display: KeyDisplay.plain,
                action: Action.toggleAdd,
              ),
              (
                label: 'EDIT',
                opens: Opens.nothing,
                display: KeyDisplay.plain,
                action: Action.toggleEdit,
              ),
              (
                label: 'DEL',
                opens: Opens.nothing,
                display: KeyDisplay.plain,
                action: Action.openDelete,
              ),
              null,
            ],
            PointEdit() => [
              null,
              (
                label: 'EDIT',
                opens: Opens.nothing,
                display: KeyDisplay.boxed,
                action: Action.toggleEdit,
              ),
              null,
              null,
            ],
            PointAdd() => [
              (
                label: 'ADD',
                opens: Opens.nothing,
                display: KeyDisplay.boxed,
                action: Action.toggleAdd,
              ),
              null,
              null,
              null,
            ],
          },
        ],
      },
      right: switch ((menu, subPage)) {
        (OpenMenu.zoom, _) => [],
        // The route window takes R2 to R5; see routeWindow.
        (_, RouteSubPage()) => [
          (
            label: pagingUp,
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.pageRouteForward,
          ),
          null,
          null,
          null,
          null,
          (
            label: pagingDown,
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.pageRouteBack,
          ),
        ],
        (_, _) => [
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
            label: centerMark,
            opens: Opens.nothing,
            display: switch (centering) {
              Centering.free => KeyDisplay.plain,
              Centering.following => KeyDisplay.boxed,
            },
            action: Action.toggleCenter,
          ),
          (
            label: 'ZOOM',
            opens: Opens.nothing,
            display: KeyDisplay.plain,
            action: Action.openZoomMenu,
          ),
          // Beside UTIL.
          if (subPage is UtilSubPage) ...[
            null,
            null,
            (
              label: 'FRAME',
              opens: Opens.nothing,
              display: switch (bezel) {
                Bezel.shown => KeyDisplay.boxed,
                Bezel.hidden => KeyDisplay.plain,
              },
              action: Action.toggleBezel,
            ),
          ],
        ],
      },
      bottom: [
        null,
        if (subPage is UtilSubPage)
          (
            label: 'LICENSE',
            opens: Opens.subPage,
            display: KeyDisplay.plain,
            action: Action.toggleLicense,
          )
        else
          (
            label: 'POINT',
            opens: Opens.subPage,
            display: switch (subPage) {
              PointSubPage() ||
              PointAdd() ||
              PointDelete() ||
              PointEdit() => KeyDisplay.boxed,
              _ => KeyDisplay.plain,
            },
            action: Action.togglePoint,
          ),
        if (subPage is UtilSubPage)
          null
        else
          (
            label: 'ROUTE',
            opens: Opens.subPage,
            display: switch (subPage) {
              RouteSubPage() => KeyDisplay.boxed,
              _ => KeyDisplay.plain,
            },
            action: Action.toggleRoute,
          ),
        switch (subPage) {
          RouteSubPage() => (
            label: 'RT MENU',
            opens: Opens.subPage,
            display: KeyDisplay.plain,
            action: Action.toggleRouteMenu,
          ),
          PointSubPage() || PointAdd() || PointDelete() || PointEdit() => (
            label: 'PT MENU',
            opens: Opens.subPage,
            display: KeyDisplay.plain,
            action: Action.togglePointMenu,
          ),
          NoSubPage() || ShowSubPage() || UtilSubPage() => (
            label: 'UTIL',
            opens: Opens.subPage,
            display: subPage is UtilSubPage
                ? KeyDisplay.boxed
                : KeyDisplay.plain,
            action: Action.toggleUtil,
          ),
        },
      ],
    ),
  // NEW and DELETE are a selection menu, not keys; see routeMenu.
  RouteMenuMode() => (
    top: [null, null, null, null],
    left: [],
    right: [
      null,
      null,
      null,
      null,
      (
        label: 'REVERSE\nROUTE',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.reverseRoute,
      ),
    ],
    bottom: [
      (
        label: pagingBack,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.pageRoutesBack,
      ),
      (
        label: pagingForward,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.pageRoutesForward,
      ),
      (
        label: 'ROUTE',
        opens: Opens.subPage,
        display: KeyDisplay.partial,
        action: Action.toggleRoute,
      ),
      (
        label: 'RT MENU',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.toggleRouteMenu,
      ),
    ],
  ),
  // The rows' expand keys are drawn with their rows; see pointMenu.
  PointMenuMode() => (
    top: [
      (
        label: pagingBack,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.pagePointsBack,
      ),
      (
        label: pagingForward,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.pagePointsForward,
      ),
      null,
      null,
    ],
    left: [],
    right: [],
    bottom: [
      null,
      (
        label: 'POINT',
        opens: Opens.subPage,
        display: KeyDisplay.partial,
        action: Action.togglePoint,
      ),
      null,
      (
        label: 'PT MENU',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.togglePointMenu,
      ),
    ],
  ),
  // The licenses take both columns; see Shell.
  LicenseMode() => (
    top: [null, null, null, null],
    left: [],
    right: [],
    bottom: [
      null,
      (
        label: 'LICENSE',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.toggleLicense,
      ),
      null,
      (
        label: 'UTIL',
        opens: Opens.subPage,
        display: KeyDisplay.partial,
        action: Action.toggleUtil,
      ),
    ],
  ),
};

/// The mode after [action], given the [route], the waypoint POINT opens
/// [toReview] and how many [points] there are, and what the map must do
/// for it. Changing page or sub-page closes an open selection menu.
(Mode, Effect?) step(
  Mode mode,
  Action action, {
  List<int> route = const [],
  int? toReview,
  int points = 0,
}) {
  final (next, effect) = _step(
    mode,
    action,
    route: route,
    toReview: toReview,
    points: points,
  );
  return (_samePage(mode, next) ? next : _menuClosed(next), effect);
}

/// Whether [a] and [b] show the same page and sub-page.
bool _samePage(Mode a, Mode b) =>
    a.runtimeType == b.runtimeType &&
    mapOf(a).subPage.runtimeType == mapOf(b).subPage.runtimeType;

/// [mode] with no selection menu open.
Mode _menuClosed(Mode mode) => switch (mode) {
  final MapMode map => map.copyWith(menu: OpenMenu.none),
  RouteMenuMode(:final map, :final select, :final scroll, :final deleting) =>
    RouteMenuMode(
      map: map.copyWith(menu: OpenMenu.none),
      select: select,
      scroll: scroll,
      deleting: deleting,
    ),
  PointMenuMode(:final map, :final scroll, :final expanded) => PointMenuMode(
    map: map.copyWith(menu: OpenMenu.none),
    scroll: scroll,
    expanded: expanded,
  ),
  LicenseMode(:final map) => LicenseMode(
    map: map.copyWith(menu: OpenMenu.none),
  ),
};

(Mode, Effect?) _step(
  Mode mode,
  Action action, {
  List<int> route = const [],
  int? toReview,
  int points = 0,
}) => switch ((mode, action)) {
  (
    MapMode(
          subPage: PointSubPage() || PointAdd() || PointDelete() || PointEdit(),
        ) &&
        final map,
    Action.togglePointMenu,
  ) =>
    (PointMenuMode(map: map), null),
  (PointMenuMode(:final map), Action.togglePointMenu) => (
    map.copyWith(subPage: const PointSubPage()),
    null,
  ),
  (PointMenuMode(:final map), Action.togglePoint) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (final PointMenuMode menu, Action.pagePointsForward) => (
    menu._scrolled(
      math.min(
        (menu.scroll ~/ pointMenuRows + 1) * pointMenuRows,
        _lastPointPage(points),
      ),
    ),
    null,
  ),
  (final PointMenuMode menu, Action.pagePointsBack) => (
    menu._scrolled(
      math.max(0, ((menu.scroll - 1) ~/ pointMenuRows) * pointMenuRows),
    ),
    null,
  ),
  (
    final PointMenuMode menu,
    Action.scrollPointsForward || Action.scrollPointsBack,
  ) =>
    (
      menu._scrolled(
        (menu.scroll + (action == Action.scrollPointsForward ? 1 : -1)).clamp(
          0,
          _lastPointPage(points),
        ),
      ),
      null,
    ),
  (MapMode(subPage: UtilSubPage()) && final map, Action.toggleLicense) => (
    LicenseMode(map: map),
    null,
  ),
  (LicenseMode(:final map), Action.toggleLicense) => (map, null),
  (MapMode(subPage: UtilSubPage()) && final map, Action.openDeleteMaps) => (
    map.copyWith(subPage: const UtilSubPage(format: UtilFormat.deleteMaps)),
    null,
  ),
  (MapMode(subPage: UtilSubPage()) && final map, Action.closeDeleteMaps) => (
    map.copyWith(subPage: const UtilSubPage()),
    null,
  ),
  (LicenseMode(:final map), Action.toggleUtil) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (MapMode(subPage: UtilSubPage()) && final map, Action.toggleUtil) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (final MapMode map, Action.toggleUtil) => (
    map.copyWith(subPage: const UtilSubPage()),
    null,
  ),
  (MapMode(subPage: ShowSubPage()) && final map, Action.toggleShow) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (final MapMode map, Action.toggleShow) => (
    map.copyWith(subPage: const ShowSubPage()),
    null,
  ),
  (final MapMode map, Action.toggleWaypointData) => (
    map.copyWith(
      waypointData: switch (map.waypointData) {
        WaypointData.shown => WaypointData.hidden,
        WaypointData.hidden => WaypointData.shown,
      },
    ),
    null,
  ),
  (final MapMode map, Action.toggleGrid) => (
    map.copyWith(
      grid: switch (map.grid) {
        Grid.shown => Grid.hidden,
        Grid.hidden => Grid.shown,
      },
    ),
    null,
  ),
  (final MapMode map, Action.toggleContours) => (
    map.copyWith(
      contours: switch (map.contours) {
        Contours.shown => Contours.hidden,
        Contours.hidden => Contours.shown,
      },
    ),
    null,
  ),
  (final MapMode map, Action.toggleBezel) => (
    map.copyWith(
      bezel: switch (map.bezel) {
        Bezel.shown => Bezel.hidden,
        Bezel.hidden => Bezel.shown,
      },
    ),
    null,
  ),
  (MapMode(subPage: RouteSubPage()) && final map, Action.toggleRouteMenu) => (
    RouteMenuMode(map: map),
    null,
  ),
  (RouteMenuMode(:final map), Action.toggleRouteMenu) => (
    map.copyWith(subPage: const RouteSubPage()),
    null,
  ),
  (RouteMenuMode(:final map), Action.toggleRoute) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (final RouteMenuMode menu, Action.selectNewRoute) => (
    menu.copyWith(select: RouteSelect.newRoute),
    null,
  ),
  (final RouteMenuMode menu, Action.abortRouteDelete) => (menu._renewed, null),
  (final RouteMenuMode menu, Action.pageRoutesForward) => (
    menu.copyWith(
      scroll: math.min(
        (menu.scroll ~/ routeMenuColumns + 1) * routeMenuColumns,
        routeNames.length - routeMenuColumns,
      ),
    ),
    null,
  ),
  (final RouteMenuMode menu, Action.pageRoutesBack) => (
    menu.copyWith(
      scroll: math.max(
        0,
        ((menu.scroll - 1) ~/ routeMenuColumns) * routeMenuColumns,
      ),
    ),
    null,
  ),
  (final RouteMenuMode menu, Action.selectDeleteRoute) => (
    menu.copyWith(select: RouteSelect.delete),
    null,
  ),
  (
    final RouteMenuMode menu,
    Action.scrollRoutesForward || Action.scrollRoutesBack,
  ) =>
    (
      menu.copyWith(
        scroll: (menu.scroll + (action == Action.scrollRoutesForward ? 1 : -1))
            .clamp(0, routeNames.length - routeMenuColumns),
      ),
      null,
    ),
  (final MapMode map, Action.togglePresentPosition) => (
    map.copyWith(
      presentPosition: switch (map.presentPosition) {
        PresentPosition.hidden => PresentPosition.shown,
        PresentPosition.shown => PresentPosition.hidden,
      },
    ),
    null,
  ),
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
  (MapMode(centering: Centering.free) && final map, Action.toggleCenter) => (
    map.copyWith(centering: Centering.following),
    Effect.centerOnPosition,
  ),
  (MapMode(centering: Centering.following) && final map, Action.toggleCenter) =>
    (map.copyWith(centering: Centering.free), null),
  (
    MapMode(
          subPage: PointSubPage() || PointAdd() || PointDelete() || PointEdit(),
        ) &&
        final map,
    Action.togglePoint,
  ) =>
    (map.copyWith(subPage: const NoSubPage()), null),
  (final MapMode map, Action.togglePoint) => (
    map.copyWith(subPage: PointSubPage(reviewing: toReview)),
    null,
  ),
  (MapMode(subPage: RouteSubPage()) && final map, Action.toggleRoute) => (
    map.copyWith(subPage: const NoSubPage()),
    null,
  ),
  (final MapMode map, Action.toggleRoute) => (
    map.copyWith(subPage: const RouteSubPage()),
    null,
  ),
  (MapMode(subPage: final RouteSubPage page) && final map, Action.toggleAdd) =>
    (
      map.copyWith(
        subPage: switch (page.format) {
          RouteFormat.add => page._inFormat(RouteFormat.plain),
          _ => _withEnd(page._inFormat(RouteFormat.add), page, route),
        },
      ),
      null,
    ),
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.toggleRouteDelete,
  ) =>
    (
      map.copyWith(
        subPage: page._inFormat(
          page.format == RouteFormat.delete
              ? RouteFormat.plain
              : RouteFormat.delete,
        ),
      ),
      null,
    ),
  // Taps in DRAW format never review, so none is kept.
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.toggleRouteDraw,
  ) =>
    (
      map.copyWith(
        subPage: page.format == RouteFormat.draw
            ? page._inFormat(RouteFormat.plain)
            : RouteSubPage(format: RouteFormat.draw, scroll: page.scroll),
      ),
      null,
    ),
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.toggleRouteDirect,
  ) =>
    (
      map.copyWith(
        subPage: page._inFormat(
          page.format == RouteFormat.direct
              ? RouteFormat.plain
              : RouteFormat.direct,
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.pageRouteForward,
  ) =>
    (
      map.copyWith(
        subPage: page.copyWith(
          scroll: math.min(
            (_scrollOf(page, route) ~/ _windowSlots + 1) * _windowSlots,
            _maxScroll(page, route),
          ),
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.pageRouteBack,
  ) =>
    (
      map.copyWith(
        subPage: page.copyWith(
          scroll: math.max(
            0,
            ((_scrollOf(page, route) - 1) ~/ _windowSlots) * _windowSlots,
          ),
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: final RouteSubPage page) && final map,
    Action.scrollRouteForward || Action.scrollRouteBack,
  ) =>
    (
      map.copyWith(
        subPage: page.copyWith(
          scroll:
              (_scrollOf(page, route) +
                      (action == Action.scrollRouteForward ? 1 : -1))
                  .clamp(0, _maxScroll(page, route)),
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: PointSubPage(:final reviewing, :final prompt)) &&
        final map,
    Action.togglePointPrompt,
  ) =>
    (
      map.copyWith(
        subPage: PointSubPage(
          reviewing: reviewing,
          prompt: switch (prompt) {
            PointPrompt.none => PointPrompt.point,
            PointPrompt.point => PointPrompt.none,
          },
        ),
      ),
      null,
    ),
  (
    MapMode(
          subPage: PointDelete(:final reviewing, many: null, :final prompt),
        ) &&
        final map,
    Action.togglePointPrompt,
  ) =>
    (
      map.copyWith(
        subPage: PointDelete(
          reviewing: reviewing,
          prompt: switch (prompt) {
            PointPrompt.none => PointPrompt.point,
            PointPrompt.point => PointPrompt.none,
          },
        ),
      ),
      null,
    ),
  (
    MapMode(
          subPage: final RouteSubPage page &&
              RouteSubPage(format: RouteFormat.add),
        ) &&
        final map,
    Action.togglePointPrompt,
  ) =>
    (
      map.copyWith(
        subPage: RouteSubPage(
          format: page.format,
          reviewing: page.reviewing,
          scroll: page.scroll,
          prompt: switch (page.prompt) {
            PointPrompt.none => PointPrompt.point,
            PointPrompt.point => PointPrompt.none,
          },
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: PointSubPage(:final reviewing)) && final map,
    Action.toggleEdit,
  ) =>
    (map.copyWith(subPage: PointEdit(reviewing: reviewing)), null),
  (
    MapMode(subPage: PointEdit(:final reviewing)) && final map,
    Action.toggleEdit,
  ) =>
    (map.copyWith(subPage: PointSubPage(reviewing: reviewing)), null),
  (
    MapMode(subPage: PointEdit(reviewing: final index?, :final field)) &&
        final map,
    Action.editType,
  ) =>
    (
      map.copyWith(
        subPage: PointEdit(
          reviewing: index,
          field: field == null ? PointField.type : null,
        ),
      ),
      null,
    ),
  (
    MapMode(subPage: PointSubPage(:final reviewing)) && final map,
    Action.toggleAdd,
  ) =>
    (map.copyWith(subPage: PointAdd(reviewed: reviewing)), null),
  (
    MapMode(subPage: PointAdd(naming: null, :final keyed, :final reviewed)) &&
        final map,
    Action.toggleKeyPoint,
  ) =>
    (
      map.copyWith(
        subPage: PointAdd(
          keyed: keyed == null ? (type: PointType.waypoint, label: '') : null,
          reviewed: reviewed,
        ),
      ),
      null,
    ),
  // Leaving it reviews again the point under review before.
  (
    MapMode(subPage: PointAdd(:final reviewed)) && final map,
    Action.toggleAdd,
  ) =>
    (map.copyWith(subPage: PointSubPage(reviewing: reviewed)), null),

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
    MapMode(subPage: PointDelete(:final many)) && final map,
    Action.toggleMultipleDelete,
  ) =>
    (
      map.copyWith(
        subPage: many == null
            ? const PointDelete(many: {})
            : const PointDelete(),
      ),
      null,
    ),

  (final MapMode map, Action.openZoomMenu) => (
    map.copyWith(menu: OpenMenu.zoom),
    null,
  ),
  (final MapMode map, Action.openBrightnessMenu) => (
    map.copyWith(menu: OpenMenu.brightness),
    null,
  ),
  (final MapMode map, Action.openHueMenu) => (
    map.copyWith(menu: OpenMenu.hue),
    null,
  ),
  (final MapMode map, Action.closeMenu) => (
    map.copyWith(menu: OpenMenu.none),
    null,
  ),
  // The key is not shown in this mode.
  _ => (mode, null),
};

/// What the status window shows.
sealed class Status {
  const Status();
}

/// A waypoint's review, as [text]: information over the map rather than
/// on it.
final class PointReview extends Status {
  const PointReview(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is PointReview && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'PointReview($text)';
}

/// A prompt to choose one of [choices], listed above [prompt]; see
/// choose.
final class ChoicePrompt extends Status {
  const ChoicePrompt({required this.prompt, required this.choices});

  final String prompt;
  final List<String> choices;

  @override
  bool operator ==(Object other) =>
      other is ChoicePrompt &&
      other.prompt == prompt &&
      _sameList(other.choices, choices);

  @override
  int get hashCode => Object.hash(prompt, Object.hashAll(choices));

  @override
  String toString() => 'ChoicePrompt($prompt, $choices)';
}

bool _sameList(List<String> a, List<String> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

/// A prompt for text: [prompt] before a field taking up to [limit]
/// characters, uppercase, holding [initial] at first; see enterText.
final class TextPrompt extends Status {
  const TextPrompt({
    required this.prompt,
    required this.limit,
    this.initial = '',
    this.keys = PromptKeys.letters,
  });

  final String prompt;
  final int limit;
  final String initial;

  /// The keyboard it brings up.
  final PromptKeys keys;

  @override
  bool operator ==(Object other) =>
      other is TextPrompt &&
      other.prompt == prompt &&
      other.limit == limit &&
      other.initial == initial &&
      other.keys == keys;

  @override
  int get hashCode => Object.hash(prompt, limit, initial, keys);

  @override
  String toString() => 'TextPrompt($prompt, $limit, $initial, $keys)';
}

/// The keyboard a text prompt brings up: letters and digits, or only
/// digits, for an entry that takes nothing else.
enum PromptKeys { letters, digits }

/// The status window in [mode] on [date], given the [waypoints] on the map,
/// the [elevations] known of their places, in meters, and the phone's
/// position [here], if known; null when the window is not shown.
Status? status(
  Mode mode,
  List<Waypoint> waypoints, {
  Place? here,
  required DateTime date,
  Map<Place, double> elevations = const {},
  List<int> route = const [],
  Navigation navigation = const Navigation(),
}) {
  if (mode case MapMode(
    subPage: PointSubPage(prompt: PointPrompt.point) ||
        PointDelete(prompt: PointPrompt.point) ||
        RouteSubPage(prompt: PointPrompt.point),
  )) {
    // Holding the W every waypoint's number starts with, the rest digits.
    return const TextPrompt(
      prompt: 'POINT:',
      limit: indexLimit,
      initial: 'W',
      keys: PromptKeys.digits,
    );
  }
  if (mode case MapMode(
    subPage: PointEdit(reviewing: final index?, field: final field?),
  )) {
    return switch (waypointNumbered(waypoints, index)) {
      final waypoint? => _pointPrompt(waypoint, field),
      null => null,
    };
  }
  // ADD format's point to add is chosen, not reviewed.
  final index = switch (mode) {
    MapMode(subPage: RouteSubPage(format: RouteFormat.add)) => null,
    _ => reviewed(mode),
  };
  if (index != null) {
    final waypoint = waypointNumbered(waypoints, index);
    return waypoint == null
        ? null
        : PointReview(
            switch (mode) {
              MapMode(subPage: RouteSubPage()) => routeReviewLines(
                waypoint,
                here: here,
                date: date,
                via: routeVia(navigation, route, waypoints, index),
              ),
              _ => reviewLines(
                waypoint,
                here: here,
                date: date,
                elevation: elevations[waypoint.position],
              ),
            }.join('\n'),
          );
  }
  return switch (mode) {
    MapMode(subPage: PointAdd(naming: final index?, :final field)) =>
      switch (waypointNumbered(waypoints, index)) {
        final waypoint? => _pointPrompt(waypoint, field),
        null => null,
      },
    MapMode(
      subPage: PointAdd(naming: null, keyed: final keyed?, :final field),
    ) =>
      _keyedPrompt(nextIndexText(waypoints), keyed, field, here),
    MapMode(subPage: PointAdd(naming: null)) ||
    MapMode(
      subPage: RouteSubPage(format: RouteFormat.draw),
    ) => PointReview(nextPointLines(nextIndexText(waypoints)).join('\n')),
    _ => null,
  };
}

/// The prompt for [waypoint]'s [field], holding what it has now.
Status _pointPrompt(Waypoint waypoint, PointField field) => switch (field) {
  PointField.type => ChoicePrompt(
    prompt: '${waypoint.indexText} TYPE:',
    choices: [for (final type in PointType.values) type.text],
  ),
  PointField.label => TextPrompt(
    prompt: '${waypoint.indexText} LABEL:',
    limit: labelLimit,
    initial: waypoint.label ?? '',
  ),
  PointField.place => _placePrompt(waypoint.indexText, waypoint.position),
};

/// The prompt for the place of the waypoint numbered [indexText], holding
/// [place], if known.
TextPrompt _placePrompt(String indexText, Place? place) => TextPrompt(
  prompt: '$indexText LAT/LONG:',
  limit: _placeLimit,
  initial: place == null ? '' : latLonText(place),
);

/// Room for a place written as [latLonText] writes it, zero-padded.
const _placeLimit = 21;

/// The prompt for [keyed]'s [field], the waypoint to be numbered
/// [indexText], starting from [here], the phone's position, if known.
Status _keyedPrompt(
  String indexText,
  PointDraft keyed,
  PointField field,
  Place? here,
) => switch (field) {
  PointField.type => ChoicePrompt(
    prompt: '$indexText TYPE:',
    choices: [for (final type in PointType.values) type.text],
  ),
  PointField.label => TextPrompt(
    prompt: '$indexText LABEL:',
    limit: labelLimit,
    initial: keyed.label,
  ),
  PointField.place => _placePrompt(indexText, here),
};

/// The waypoint POINT opens reviewing: the one [navigation] heads to
/// along [route], or else the lowest-numbered of [waypoints]; none
/// without waypoints.
int? pointToReview(
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
) =>
    waypointNumbered(waypoints, destination(navigation, route))?.index ??
    waypoints
        .map((w) => w.index)
        .fold<int?>(
          null,
          (lowest, index) => lowest == null ? index : math.min(lowest, index),
        );

/// The waypoint status window in [mode]: on the main page and the SHOW
/// sub-page, while WAYPOINT DATA is on, the point [navigation] heads to
/// along [route], and its distance in
/// kilometers from [here] if known; both blank without a destination.
({String indexText, double? distance})? waypointStatus(
  Mode mode,
  Navigation navigation,
  List<int> route,
  List<Waypoint> waypoints,
  Place? here,
) => switch ((
  mode,
  waypointNumbered(waypoints, destination(navigation, route)),
)) {
  (
    MapMode(
      subPage: NoSubPage() || ShowSubPage(),
      waypointData: WaypointData.shown,
    ),
    final target?,
  ) =>
    (
      indexText: target.indexText,
      distance: here == null ? null : distanceKm(here, target.position),
    ),
  (
    MapMode(
      subPage: NoSubPage() || ShowSubPage(),
      waypointData: WaypointData.shown,
    ),
    null,
  ) =>
    (indexText: '', distance: null),
  _ => null,
};

/// Whether [mode] shows the present position: POSITION on, on the main page
/// or the SHOW sub-page.
PresentPosition presentPositionIn(Mode mode) => switch (mode) {
  MapMode(
    subPage: NoSubPage() || ShowSubPage(),
    presentPosition: PresentPosition.shown,
  ) =>
    PresentPosition.shown,
  _ => PresentPosition.hidden,
};

/// The present position window's width, in characters.
const int _presentPositionWidth = 31;

/// The present position window's two lines for the phone at [here], laid
/// out in the TSD's columns, while [mode] shows the present position; null
/// otherwise or without a fix. While the position is [Freshness.live], it
/// gives the fix's accuracy, [accuracyM], the radius in meters it is likely
/// within; once stale, how long ago at [now] the [lastFix] was. Columns for
/// data not kept yet stay blank.
List<String>? presentPositionLines(
  Mode mode,
  Place? here, {
  required double? accuracyM,
  required Freshness freshness,
  required DateTime? lastFix,
  required DateTime now,
}) => switch ((presentPositionIn(mode), here)) {
  (PresentPosition.shown, final here?) => [
    // Datum and MGRS; the fix's accuracy, or its age.
    switch ((freshness, accuracyM, lastFix)) {
      (Freshness.live, final meters?, _) => _accuracyText(meters),
      (Freshness.stale, _, final at?) => 'LAST ${_ageText(now.difference(at))}',
      _ => '',
    }.padLeft(_presentPositionWidth),
    // Latitude and longitude; altitude.
    latLonText(here).padRight(_presentPositionWidth),
  ],
  _ => null,
};

/// [meters] of accuracy, as ±, in meters or, from a kilometer, in tenths of
/// one.
String _accuracyText(double meters) => meters < 999.5
    ? '±${meters.round()}M'
    : '±${(meters / 1000).toStringAsFixed(1)}KM';

/// [age] in its largest whole unit: seconds, minutes or hours.
String _ageText(Duration age) => switch (age) {
  Duration(inHours: final hours) when hours > 0 => '$hours H',
  Duration(inMinutes: final minutes) when minutes > 0 => '$minutes MIN',
  Duration(:final inSeconds) => '$inSeconds S',
};

/// What a tap on the map does.
enum MapTap {
  /// Drops a waypoint where it touched.
  dropWaypoint,

  /// Reviews the waypoint it touched; stops reviewing when it touches none.
  reviewWaypoint,

  /// As [reviewWaypoint], but only for a waypoint the ROUTE sub-page can
  /// choose; see pickOnRoute.
  pickOnRoute,

  /// Takes the waypoint it touched out of the route.
  leaveRoute,

  /// Sets a direct route to the waypoint it touched.
  directTo,

  /// Puts the waypoint it touched, or else a new one where it touched, on
  /// the route's end.
  drawPoint,
}

/// What a tap on the map does in [mode], if anything.
MapTap? mapTap(Mode mode) => switch (mode) {
  MapMode(subPage: PointAdd(naming: null, keyed: null)) ||
  MapMode(
    subPage: PointAdd(naming: null, field: PointField.place),
  ) => MapTap.dropWaypoint,
  MapMode(subPage: PointAdd(keyed: PointDraft())) => null,
  MapMode(subPage: PointAdd(naming: int())) => null,
  MapMode(subPage: PointDelete(many: Set())) => null,
  MapMode(subPage: PointSubPage() || PointDelete() || PointEdit(field: null)) =>
    MapTap.reviewWaypoint,
  MapMode(subPage: PointEdit(field: PointField())) => null,
  MapMode(subPage: RouteSubPage(format: RouteFormat.delete)) =>
    MapTap.leaveRoute,
  MapMode(subPage: RouteSubPage(format: RouteFormat.direct)) => MapTap.directTo,
  MapMode(subPage: RouteSubPage(format: RouteFormat.draw)) => MapTap.drawPoint,
  MapMode(subPage: RouteSubPage()) => MapTap.pickOnRoute,
  MapMode(subPage: NoSubPage() || ShowSubPage() || UtilSubPage()) ||
  RouteMenuMode() ||
  PointMenuMode() ||
  LicenseMode() => null,
};

/// [mode] after a tap on the waypoint at [index], or clear of every
/// waypoint when null: reviewing it. On the ROUTE sub-page, a tap clear of
/// them, or on the one under review, reviews none; the POINT sub-page
/// always keeps one, see keepReviewing.
Mode review(Mode mode, int? index) {
  int? kept(int? reviewing) => index ?? reviewing;
  int? toggled(int? reviewing) => index == reviewing ? null : index;
  return switch (mode) {
    MapMode(subPage: PointSubPage(:final reviewing)) && final map =>
      map.copyWith(subPage: PointSubPage(reviewing: kept(reviewing))),
    MapMode(subPage: PointDelete(:final reviewing)) && final map =>
      map.copyWith(subPage: PointDelete(reviewing: kept(reviewing))),
    MapMode(subPage: PointEdit(:final reviewing, field: null)) && final map =>
      map.copyWith(subPage: PointEdit(reviewing: kept(reviewing))),
    MapMode(subPage: final RouteSubPage page) && final map => map.copyWith(
      subPage: RouteSubPage(
        format: page.format,
        reviewing: toggled(page.reviewing),
        scroll: page.scroll,
        prompt: page.prompt,
      ),
    ),
    _ => mode,
  };
}

/// [mode] on the POINT sub-page, or its DEL or EDIT format, reviewing
/// [toReview] if it reviews none: there is always a point under review
/// while there is one to review. Choosing many to delete reviews none.
Mode keepReviewing(Mode mode, int? toReview) => switch (mode) {
  MapMode(subPage: PointSubPage(reviewing: null, :final prompt)) && final map =>
    map.copyWith(
      subPage: PointSubPage(reviewing: toReview, prompt: prompt),
    ),
  MapMode(subPage: PointDelete(reviewing: null, many: null, :final prompt)) &&
      final map =>
    map.copyWith(
      subPage: PointDelete(reviewing: toReview, prompt: prompt),
    ),
  MapMode(subPage: PointEdit(reviewing: null, :final field)) && final map =>
    map.copyWith(
      subPage: PointEdit(reviewing: toReview, field: field),
    ),
  _ => mode,
};

/// [waypoints] once a key press takes [mode] to [next]: a point being
/// added, its type or label still to come, goes if the press leaves it
/// unfinished.
List<Waypoint> leaveUnfinished(
  Mode mode,
  Mode next,
  List<Waypoint> waypoints,
) => switch ((mode, next)) {
  (
    MapMode(subPage: PointAdd(naming: final index?)),
    MapMode(subPage: PointAdd(naming: final still?)),
  )
      when still == index =>
    waypoints,
  (MapMode(subPage: PointAdd(naming: final index?)), _) => deleteWaypoint(
    waypoints,
    index,
  ),
  _ => waypoints,
};

/// [mode] after a tap on the ROUTE sub-page on the waypoint at [index],
/// or clear of every waypoint when null, as [review] does, but only for
/// the waypoints it can choose: in ADD format, those off [route], the one
/// chosen being the one to add; otherwise those on it, and the point of a
/// direct route under [navigation].
Mode pickOnRoute(
  Mode mode,
  List<int> route,
  Navigation navigation,
  int? index,
) => switch ((mode, index)) {
  (_, null) => review(mode, index),
  (MapMode(subPage: RouteSubPage(format: RouteFormat.add)), final index?) =>
    route.contains(index) ? mode : review(mode, index),
  (_, final index?) =>
    route.contains(index) || index == navigation.direct
        ? review(mode, index)
        : mode,
};

/// What a one-finger drag on the map does.
enum MapDrag {
  /// Moves the map: pans it, or under the crosshairs turns it.
  move,

  /// Draws a box from where it starts to where it ends, selecting the
  /// waypoints in it; see selectForDelete.
  select,
}

/// What a one-finger drag on the map does in [mode].
MapDrag mapDrag(Mode mode) => switch (mode) {
  MapMode(subPage: PointDelete(many: Set())) => MapDrag.select,
  _ => MapDrag.move,
};

/// [mode] with the waypoints [indexes], those a drag boxed, selected for
/// YES to delete, in place of those selected before; unchanged outside
/// MULTIPLE.
Mode selectForDelete(Mode mode, Set<int> indexes) => switch (mode) {
  MapMode(subPage: PointDelete(many: Set())) && final map => map.copyWith(
    subPage: PointDelete(many: indexes),
  ),
  _ => mode,
};

/// The waypoints whose labels [mode] highlights: those selected in
/// MULTIPLE, or else the one under review.
Set<int> highlighted(Mode mode) => switch (mode) {
  MapMode(subPage: PointDelete(many: final many?)) => many,
  _ => {?reviewed(mode)},
};

/// The index of the waypoint under review in [mode], if any.
int? reviewed(Mode mode) => switch (mode) {
  MapMode(
    subPage: PointSubPage(:final reviewing) ||
        PointDelete(:final reviewing) ||
        PointEdit(:final reviewing) ||
        RouteSubPage(:final reviewing),
  ) =>
    reviewing,
  _ => null,
};

/// [waypoints] with a new one at [position], and [mode] prompting for its
/// label.
(Mode, List<Waypoint>) drop(
  Mode mode,
  List<Waypoint> waypoints,
  Place position,
) => switch (mode) {
  MapMode(subPage: PointAdd(keyed: final keyed?, field: PointField.place)) &&
      final map =>
    _keyedAt(map, waypoints, keyed, position),
  final MapMode map => (
    map.copyWith(
      subPage: PointAdd(
        naming: nextIndex(waypoints),
        reviewed: switch (map.subPage) {
          PointAdd(:final reviewed) => reviewed,
          _ => null,
        },
      ),
    ),
    addWaypoint(waypoints, position),
  ),
  RouteMenuMode() || PointMenuMode() || LicenseMode() => (mode, waypoints),
};

/// [keyed] made a waypoint at [place], under review on the POINT
/// sub-page, as on the TSD.
(Mode, List<Waypoint>) _keyedAt(
  MapMode map,
  List<Waypoint> waypoints,
  PointDraft keyed,
  Place place,
) {
  final index = nextIndex(waypoints);
  return (
    map.copyWith(subPage: PointSubPage(reviewing: index)),
    nameWaypoint(
      retypeWaypoint(addWaypoint(waypoints, place), index, keyed.type),
      index,
      keyed.label,
    ),
  );
}

/// The [choice]th of [mode]'s choices taken: at ADD's or EDIT's TYPE,
/// [waypoints] with the prompted-for waypoint of that type, prompting for
/// its label.
(Mode, List<Waypoint>) choose(
  Mode mode,
  List<Waypoint> waypoints,
  int choice,
) => switch (mode) {
  MapMode(
        subPage: PointEdit(reviewing: final index?, field: PointField.type),
      ) &&
      final map =>
    (
      map.copyWith(
        subPage: PointEdit(reviewing: index, field: PointField.label),
      ),
      retypeWaypoint(waypoints, index, PointType.values[choice]),
    ),
  MapMode(
        subPage: PointAdd(
          naming: final index?,
          field: PointField.type,
          :final reviewed,
        ),
      ) &&
      final map =>
    (
      map.copyWith(
        subPage: PointAdd(
          naming: index,
          field: PointField.label,
          reviewed: reviewed,
        ),
      ),
      retypeWaypoint(waypoints, index, PointType.values[choice]),
    ),
  MapMode(
        subPage: PointAdd(
          keyed: (type: _, :final label),
          field: PointField.type,
          :final reviewed,
        ),
      ) &&
      final map =>
    (
      map.copyWith(
        subPage: PointAdd(
          keyed: (type: PointType.values[choice], label: label),
          field: PointField.label,
          reviewed: reviewed,
        ),
      ),
      waypoints,
    ),
  _ => (mode, waypoints),
};

/// [text] entered at [mode]'s prompt, and the prompt closed: at ADD's,
/// [waypoints] with the prompted-for waypoint called [text], out of ADD
/// format; at EDIT's, the same, staying in EDIT format; at POINT>'s, [mode]
/// reviewing the waypoint [text] names, if any, or on the ROUTE sub-page
/// choosing it to add, if it is off [route]; at TYPE>'s LAT/LONG, the
/// keyed-in waypoint made at the place [text] gives. Text a prompt can't
/// take leaves [mode] and [waypoints] as they were, the prompt open.
(Mode, List<Waypoint>) enterText(
  Mode mode,
  List<Waypoint> waypoints,
  String text, {
  List<int> route = const [],
}) => switch (mode) {
  MapMode(
        subPage: PointAdd(
          keyed: (:final type, label: _),
          field: PointField.label,
          :final reviewed,
        ),
      ) &&
      final map =>
    (
      map.copyWith(
        subPage: PointAdd(
          keyed: (type: type, label: text),
          field: PointField.place,
          reviewed: reviewed,
        ),
      ),
      waypoints,
    ),
  MapMode(subPage: PointAdd(keyed: final keyed?, field: PointField.place)) &&
      final map =>
    switch (placeFromText(text) ??
        waypointNumbered(waypoints, indexNamed(waypoints, text))?.position) {
      final place? => _keyedAt(map, waypoints, keyed, place),
      null => (mode, waypoints),
    },
  MapMode(subPage: PointAdd(naming: final index?, field: PointField.label)) &&
      final map =>
    (
      map.copyWith(subPage: PointSubPage(reviewing: index)),
      nameWaypoint(waypoints, index, text),
    ),
  MapMode(
        subPage: PointEdit(reviewing: final index?, field: PointField.label),
      ) &&
      final map =>
    (
      map.copyWith(subPage: PointEdit(reviewing: index)),
      nameWaypoint(waypoints, index, text),
    ),
  MapMode(subPage: PointSubPage(prompt: PointPrompt.point, :final reviewing)) &&
      final map =>
    (
      map.copyWith(
        subPage: PointSubPage(
          reviewing: indexNamed(waypoints, text) ?? reviewing,
        ),
      ),
      waypoints,
    ),
  MapMode(subPage: PointDelete(prompt: PointPrompt.point, :final reviewing)) &&
      final map =>
    (
      map.copyWith(
        subPage: PointDelete(
          reviewing: indexNamed(waypoints, text) ?? reviewing,
        ),
      ),
      waypoints,
    ),
  MapMode(
        subPage: final RouteSubPage page &&
            RouteSubPage(prompt: PointPrompt.point),
      ) &&
      final map =>
    (
      map.copyWith(
        subPage: RouteSubPage(
          format: page.format,
          reviewing: switch (indexNamed(waypoints, text)) {
            final index? when !route.contains(index) => index,
            _ => page.reviewing,
          },
          scroll: page.scroll,
        ),
      ),
      waypoints,
    ),
  _ => (mode, waypoints),
};

/// YES in the DEL format: [waypoints] and every one of [routes] without
/// the reviewed waypoint, [navigation] following, no longer going direct
/// to it, and [mode] out of DEL format; nothing changes while none is
/// reviewed.
(Mode, List<Waypoint>, Routes, Navigation) confirmDelete(
  Mode mode,
  List<Waypoint> waypoints,
  Routes routes,
  Navigation navigation,
) => switch (mode) {
  MapMode(subPage: PointDelete(many: final many?)) && final map
      when many.isNotEmpty =>
    many.fold((
      map.copyWith(subPage: const PointSubPage()),
      waypoints,
      routes,
      navigation,
    ), (deleted, index) => _deleted(deleted, index)),
  MapMode(subPage: PointDelete(many: null, reviewing: final index?)) &&
      final map =>
    _deleted((
      map.copyWith(subPage: const PointSubPage()),
      waypoints,
      routes,
      navigation,
    ), index),
  _ => (mode, waypoints, routes, navigation),
};

/// [state]'s waypoints, routes and navigation without the waypoint [index].
(Mode, List<Waypoint>, Routes, Navigation) _deleted(
  (Mode, List<Waypoint>, Routes, Navigation) state,
  int index,
) {
  final (mode, waypoints, routes, navigation) = state;
  return (
    mode,
    deleteWaypoint(waypoints, index),
    routes.leaving(index),
    switch (afterRemoval(navigation, _visits(routes.route, index))) {
      final next when next.direct == index => Navigation(leg: next.leg),
      final next => next,
    },
  );
}

/// The route positions that visit the waypoint [index].
Iterable<int> _visits(List<int> route, int index) => [
  for (final (position, i) in route.indexed)
    if (i == index) position,
];

/// The route window's slots, R2 to R5.
const _windowSlots = 4;

/// The route window's entries: the route's points, then its END.
int _entries(RouteSubPage page, List<int> route) => route.length + 1;

int _maxScroll(RouteSubPage page, List<int> route) =>
    math.max(0, _entries(page, route) - _windowSlots);

/// [adding] scrolled to show its END if [page] showed the route's last
/// point.
RouteSubPage _withEnd(
  RouteSubPage adding,
  RouteSubPage page,
  List<int> route,
) => _scrollOf(page, route) + _windowSlots >= route.length
    ? adding.copyWith(scroll: _maxScroll(adding, route))
    : adding;

/// [page]'s scroll, kept within [route] as it is now.
int _scrollOf(RouteSubPage page, List<int> route) =>
    page.scroll.clamp(0, _maxScroll(page, route));

/// A route window row: what it shows, how, and the route position its
/// slot stands for.
typedef RouteRow = ({
  String label,
  KeyDisplay display,
  Underline underline,
  int position,
});

/// The route window on the ROUTE sub-page, over slots R2 to R5: the route's
/// name, and its rows top down, the route running from the bottom up to
/// its END, null where a slot is empty. The reviewed point is boxed, the
/// point [navigation] heads to underlined, and END disabled but in ADD
/// format with a point to put there; [peek] more at each end, for a
/// swipe to bring in. Null off the ROUTE sub-page.
({String title, List<RouteRow?> rows})? routeWindow(
  Mode mode,
  List<int> route,
  Navigation navigation, {
  required String name,
  int peek = 0,
}) => switch (mode) {
  MapMode(subPage: final RouteSubPage page) => (
    title: name,
    rows: [
      for (var slot = _windowSlots - 1 + peek; slot >= -peek; slot--)
        switch (_scrollOf(page, route) + slot) {
          < 0 => null,
          final position when position < route.length => (
            label: indexTextOf(route[position]),
            display: route[position] == page.reviewing
                ? KeyDisplay.boxed
                : KeyDisplay.plain,
            underline:
                switch (navigation.direct) {
                  final direct? => route[position] == direct,
                  null => position == navigation.leg,
                }
                ? Underline.underlined
                : Underline.none,
            position: position,
          ),
          final position when position < _entries(page, route) => (
            label: 'END',
            display: switch (page) {
              RouteSubPage(format: RouteFormat.add, reviewing: int()) =>
                KeyDisplay.plain,
              _ => KeyDisplay.disabled,
            },
            underline: Underline.none,
            position: position,
          ),
          _ => null,
        },
    ],
  ),
  _ => null,
};

/// A press on the route window slot for [position] in [route]: in ADD
/// format, the chosen waypoint goes there unless the route has it already,
/// as on the TSD, ending the choice; in DEL
/// format, the point there leaves the route, [navigation] following either
/// edit; in DIR format, [navigation] goes on along the route from there,
/// ending the format. Otherwise its point is reviewed. END does only
/// ADD's.
(Mode, List<int>, Navigation) pressRouteSlot(
  Mode mode,
  List<int> route,
  Navigation navigation,
  int position,
) => switch (mode) {
  MapMode(
    subPage: RouteSubPage(format: RouteFormat.add, reviewing: final index?),
  )
      when !route.contains(index) =>
    (
      review(mode, index),
      insertIntoRoute(route, position, index),
      afterInsert(navigation, position),
    ),
  MapMode(subPage: RouteSubPage(format: RouteFormat.add)) => (
    mode,
    route,
    navigation,
  ),
  MapMode(subPage: RouteSubPage(format: RouteFormat.delete))
      when position < route.length =>
    (
      mode,
      [...route.take(position), ...route.skip(position + 1)],
      afterRemoval(navigation, [position]),
    ),
  MapMode(subPage: RouteSubPage(format: RouteFormat.direct))
      when position < route.length =>
    (_unformatted(mode), route, Navigation(leg: position)),
  _ when position < route.length => (
    review(mode, route[position]),
    route,
    navigation,
  ),
  _ => (mode, route, navigation),
};

/// DIR format's choice of the waypoint at [index], [mode] leaving DIR
/// format: a point on [route] becomes the next in its sequence, as if the
/// ones before it were passed; any other gets a direct route, as on the
/// TSD.
(Mode, Navigation) directTo(
  Mode mode,
  Navigation navigation,
  List<int> route,
  int index,
) => (
  _unformatted(mode),
  switch (route.indexOf(index)) {
    -1 => Navigation(leg: navigation.leg, direct: index),
    final position => Navigation(leg: position),
  },
);

/// A tap on the waypoint at [index] in DEL format: [route] without it,
/// [navigation] following.
(Mode, List<int>, Navigation) leaveRouteAt(
  Mode mode,
  List<int> route,
  Navigation navigation,
  int index,
) => route.contains(index)
    ? (
        mode,
        leaveRoute(route, index),
        afterRemoval(navigation, _visits(route, index)),
      )
    : (mode, route, navigation);

/// A tap in DRAW format: [route] with the waypoint at [touched] on its
/// end, or, touching none, [waypoints] with a new one at [position] and
/// that on its end; [mode] scrolled to keep the end in view. A tap on the
/// route's last point changes nothing.
(Mode, List<Waypoint>, List<int>) drawPoint(
  Mode mode,
  List<Waypoint> waypoints,
  List<int> route,
  Place position,
  int? touched,
) {
  if (touched != null && touched == route.lastOrNull) {
    return (mode, waypoints, route);
  }
  final (points, index) = switch (touched) {
    final index? => (waypoints, index),
    null => (addWaypoint(waypoints, position), nextIndex(waypoints)),
  };
  final drawn = [...route, index];
  return (
    switch (mode) {
      MapMode(subPage: final RouteSubPage page) && final map => map.copyWith(
        subPage: page.copyWith(scroll: _maxScroll(page, drawn)),
      ),
      _ => mode,
    },
    points,
    drawn,
  );
}

/// [mode] out of the ROUTE sub-page's format.
Mode _unformatted(Mode mode) => switch (mode) {
  MapMode(subPage: final RouteSubPage page) && final map => map.copyWith(
    subPage: page._inFormat(RouteFormat.plain),
  ),
  _ => mode,
};

/// How many routes the route menu shows at a time.
const routeMenuColumns = 4;

/// The route menu's page, counted from 1, that starts at or before the
/// first route it shows, and how many pages there are; null off the route
/// menu.
({int page, int pages})? routeMenuPage(Mode mode) => switch (mode) {
  RouteMenuMode(:final scroll) => (
    page: scroll ~/ routeMenuColumns + 1,
    pages: (routeNames.length / routeMenuColumns).ceil(),
  ),
  MapMode() || PointMenuMode() || LicenseMode() => null,
};

/// A route as the route menu lists it: its place in [routeNames], its
/// name, boxed while chosen, whether it is current, and its first points'
/// indexes.
typedef RouteColumn = ({
  int index,
  String name,
  KeyDisplay display,
  bool current,

  /// The lines of the route's box under its name; see [routeStats].
  List<String> stats,
});

/// The route menu's columns, left to right, from its scroll on, the route
/// chosen in DELETE boxed, or else the current one, each route's points
/// among [waypoints]; [peek] more at each end, for a swipe to bring in,
/// null past the routes. Null off the route menu.
List<RouteColumn?>? routeMenu(
  Mode mode,
  Routes routes, {
  List<Waypoint> waypoints = const [],
  int peek = 0,
}) => switch (mode) {
  RouteMenuMode(:final scroll, :final deleting) => [
    for (var i = scroll - peek; i < scroll + routeMenuColumns + peek; i++)
      if (i < 0 || i >= routeNames.length)
        null
      else
        (
          index: i,
          name: routeNames[i],
          display: i == (deleting ?? routes.current)
              ? KeyDisplay.boxed
              : KeyDisplay.plain,
          current: i == routes.current,
          stats: routeStats([
            for (final index in routes.sequences[i])
              ?waypointNumbered(waypoints, index)?.position,
          ]),
        ),
  ],
  MapMode() || PointMenuMode() || LicenseMode() => null,
};

/// A route box's lines for the route through [points]: `PTS` over how
/// many, a blank line, and `KM` over its length to a tenth, or `M` over
/// whole meters under 200 m, as in the waypoint status window; the
/// numbers held at 999 and 999.9. None for a route with no points.
List<String> routeStats(List<Place> points) {
  if (points.isEmpty) return [];
  final km = pathKm(points);
  return [
    'PTS',
    '${math.min(points.length, 999)}',
    '',
    ...km < 0.2
        ? ['M', '${(km * 1000).round()}']
        : ['KM', math.min(km, 999.9).toStringAsFixed(1)],
  ];
}

/// The current route's waypoints, for the route menu's preview map;
/// null off the route menu.
List<Waypoint>? routePreview(
  Mode mode,
  Routes routes,
  List<Waypoint> waypoints,
) => switch (mode) {
  RouteMenuMode() => [
    for (final index in routes.route) ?waypointNumbered(waypoints, index),
  ],
  MapMode() || PointMenuMode() || LicenseMode() => null,
};

/// A press on the route at [index] in the route menu: in NEW, [routes]
/// with it current, even if it was, navigation starting at its first
/// point, a direct route ending; in DELETE, [mode] with it chosen for YES
/// or NO.
(Mode, Routes, Navigation) pressRouteMenu(
  Mode mode,
  Routes routes,
  Navigation navigation,
  int index,
) => switch (mode) {
  RouteMenuMode(select: RouteSelect.newRoute) => (
    mode,
    routes.withCurrent(index),
    Navigation(origin: navigation.origin),
  ),
  final RouteMenuMode menu => (
    menu.copyWith(deleting: index),
    routes,
    navigation,
  ),
  MapMode() || PointMenuMode() || LicenseMode() => (mode, routes, navigation),
};

/// YES in the route menu's DELETE: [routes] with the chosen route emptied,
/// [navigation] following, and [mode] back in NEW; nothing changes while
/// none is chosen.
(Mode, Routes, Navigation) confirmRouteDelete(
  Mode mode,
  Routes routes,
  Navigation navigation,
) => switch (mode) {
  RouteMenuMode(deleting: final index?) && final menu => (
    menu._renewed,
    routes.withSequence(index, const []),
    index == routes.current
        ? afterRemoval(navigation, [
            for (var p = 0; p < routes.route.length; p++) p,
          ])
        : navigation,
  ),
  _ => (mode, routes, navigation),
};

/// REVERSE ROUTE: [routes] with the current one turned around,
/// [navigation] heading to the same point along it.
(Routes, Navigation) reverseRoute(Routes routes, Navigation navigation) => (
  routes.withRoute(routes.route.reversed.toList()),
  Navigation(
    leg: (routes.route.length - 1 - navigation.leg).clamp(
      0,
      routes.route.length,
    ),
    direct: navigation.direct,
    origin: navigation.origin,
  ),
);

/// The open list's scroll, [at], and the furthest it goes, [last]: the
/// route window's over [route], the route menu's, or the point menu's over
/// [points] waypoints; null with none open.
({int at, int last})? listScroll(Mode mode, List<int> route, int points) =>
    switch (mode) {
      MapMode(subPage: final RouteSubPage page) => (
        at: _scrollOf(page, route),
        last: _maxScroll(page, route),
      ),
      RouteMenuMode(:final scroll) => (
        at: scroll,
        last: routeNames.length - routeMenuColumns,
      ),
      PointMenuMode(:final scroll) => (
        at: scroll,
        last: _lastPointPage(points),
      ),
      MapMode() || LicenseMode() => null,
    };

/// How many waypoints the point menu shows at a time, one on each side
/// key's line.
const pointMenuRows = 6;

/// The scroll of the point menu's last page start, for [points] waypoints.
int _lastPointPage(int points) =>
    math.max(0, (points - 1) ~/ pointMenuRows * pointMenuRows);

/// The point menu's page, counted from 1, that starts at or before the
/// first waypoint it shows, and how many pages its [points] waypoints
/// fill; null off the point menu.
({int page, int pages})? pointMenuPage(Mode mode, int points) => switch (mode) {
  PointMenuMode(:final scroll) => (
    page: scroll ~/ pointMenuRows + 1,
    pages: _lastPointPage(points) ~/ pointMenuRows + 1,
  ),
  MapMode() || RouteMenuMode() || LicenseMode() => null,
};

/// A waypoint as the point menu lists it: its [index], its row's lines,
/// and its expand key's display, boxed while the row is expanded.
typedef PointRow = ({int index, List<String> lines, KeyDisplay display});

/// The point menu's rows, top down, from its scroll on, [waypoints] in
/// index order: each one line, or the review's lines, with its bearing on
/// [date], distance from [here] and elevation among [elevations], while
/// expanded; null past the last waypoint, and off the point menu; [peek]
/// more at each end, for a swipe to bring in.
List<PointRow?>? pointMenu(
  Mode mode,
  List<Waypoint> waypoints, {
  required Place? here,
  required DateTime date,
  Map<Place, double> elevations = const {},
  int peek = 0,
}) => switch (mode) {
  PointMenuMode(:final scroll, :final expanded) => () {
    final listed = [...waypoints]..sort((a, b) => a.index.compareTo(b.index));
    return [
      for (var i = scroll - peek; i < scroll + pointMenuRows + peek; i++)
        if (i >= 0 ? listed.elementAtOrNull(i) : null case final waypoint?)
          waypoint.index == expanded
              ? (
                  index: waypoint.index,
                  lines: reviewLines(
                    waypoint,
                    here: here,
                    date: date,
                    elevation: elevations[waypoint.position],
                  ),
                  display: KeyDisplay.boxed,
                )
              : (
                  index: waypoint.index,
                  lines: [_pointRowText(waypoint)],
                  display: KeyDisplay.plain,
                )
        else
          null,
    ];
  }(),
  MapMode() || RouteMenuMode() || LicenseMode() => null,
};

/// [waypoint]'s collapsed row in the point menu: index, type code, label
/// and coordinates, in fixed columns.
String _pointRowText(Waypoint waypoint) =>
    '${waypoint.indexText.padRight(3)} ${waypoint.type.code} '
    '${(waypoint.label ?? '').padRight(labelLimit)} '
    '${latLonText(waypoint.position)}';

/// [mode] after a press on the expand key at the waypoint [index]'s row:
/// that row expanded, or none if it was.
Mode togglePointInfo(Mode mode, int index) => switch (mode) {
  PointMenuMode(:final map, :final scroll, :final expanded) => PointMenuMode(
    map: map,
    scroll: scroll,
    expanded: index == expanded ? null : index,
  ),
  MapMode() || RouteMenuMode() || LicenseMode() => mode,
};

/// [mode] after a tap on the waypoint [index]'s row in the point menu, the
/// TSD's acquisition: back on the POINT sub-page reviewing it, the map
/// free to be centered on it.
Mode acquirePoint(Mode mode, int index) => switch (mode) {
  PointMenuMode(:final map) => map.copyWith(
    subPage: PointSubPage(reviewing: index),
    centering: Centering.free,
  ),
  MapMode() || RouteMenuMode() || LicenseMode() => mode,
};
