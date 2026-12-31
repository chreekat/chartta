import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/physics.dart' show SpringSimulation;

import '../credits/credits.dart';
import '../tracking/tracking.dart';
import '../geo/geo.dart';
import 'grid.dart';
import '../modes/mode.dart';
import '../points/waypoint.dart';
import '../routes/closing.dart';
import 'label_text.dart';
import 'soft_key.dart';

/// The TSD shell: [map] fills the display, and [mode]'s soft
/// keys are drawn over its edges: a left and a right column of slots above
/// a bottom row ending at the bottom right corner. A key press sends the
/// key's action to [onKey]. [status], if any, shows in a window above the
/// bottom row, or above the keyboard while one is up; text entered at
/// its prompt goes to [onText], and a choice tapped in it to [onChoice]. While the zoom menu is open, a drag
/// in it zooms by [onZoom], and a tap in it closes it. In DEL format, YES
/// calls [onConfirmDelete]; in UTIL's DELETE MAPS, [onConfirmMapsDelete]. [routeWindow], if any, shows over R2 to R5, a
/// press on a row sending its route position to [onRouteSlot].
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    this.status,
    this.onText,
    this.onChoice,
    this.onZoom,
    this.brightness = 1,
    this.onBrightness,
    this.hue = 0,
    this.onHue,
    this.onConfirmDelete,
    this.onConfirmMapsDelete,
    this.waypoints = const [],
    this.routeWindow,
    this.routeMenu,
    this.listScroll,
    this.onRouteMenu,
    this.onConfirmRouteDelete,
    this.routePreview,
    this.offLimits = const {},
    this.onRouteSlot,
    this.pointMenu,
    this.onPointInfo,
    this.onPointRow,
    this.commandHeading,
    this.metersPerPixel,
    this.mapPercent,
    this.credits = const [],
    this.presentPosition,
    this.waypointStatus,
    this.waypointClosingKmh,
    this.waypointEte,
    this.presentPositionFreshness = Freshness.live,
    this.advisories = const [],
    this.onClearAdvisories,
    super.key,
  });

  final Mode mode;
  final Status? status;
  final Widget map;
  final void Function(Action action) onKey;
  final Entry Function(String text)? onText;
  final void Function(int choice)? onChoice;

  /// Zoom levels to zoom in by; negative zooms out.
  final void Function(double levels)? onZoom;

  /// The map's brightness, shown in the brightness menu.
  final double brightness;

  /// The chrome's hue, in degrees, shown in the hue menu.
  final double hue;

  /// How much brighter to draw the map, as a fraction of its whole range;
  /// negative is darker.
  final void Function(double fraction)? onBrightness;

  /// Takes a drag in the hue menu, as a fraction of the whole wheel.
  final void Function(double fraction)? onHue;
  final VoidCallback? onConfirmDelete;
  final VoidCallback? onConfirmMapsDelete;

  /// The waypoints on the map, for the keys that show one's data.
  final List<Waypoint> waypoints;
  final ({String title, List<RouteRow?> rows})? routeWindow;
  final void Function(int position)? onRouteSlot;

  /// The route menu's columns, while it shows.
  final List<RouteColumn?>? routeMenu;

  /// The open list's scroll and how far it goes: the route window's, the
  /// route menu's or the point menu's.
  final ({int at, int last})? listScroll;

  /// How many entries past each end of a list [routeWindow], [routeMenu]
  /// and [pointMenu] hold, for a swipe to bring in.
  static const peek = 1;

  /// A press on the route at this place in the route menu.
  final void Function(int index)? onRouteMenu;

  /// YES in the route menu's DELETE.
  final VoidCallback? onConfirmRouteDelete;

  /// The route menu's preview map's waypoints, if it is open: the map
  /// shows in [previewWindow], or none there without any.
  final List<Waypoint>? routePreview;

  /// The actions whose keys show disabled; see softKeys.
  final Set<Action> offLimits;

  /// The point menu's rows, while it shows.
  final List<PointRow?>? pointMenu;

  /// A press on the expand key at the row of the waypoint with this index.
  final void Function(int index)? onPointInfo;

  /// A tap on the row of the waypoint with this index, off its expand key.
  final void Function(int index)? onPointRow;

  /// The magnetic bearing to the point navigation heads to, if known.
  final double? commandHeading;

  /// The map's scale at the display's center, once known.
  final double? metersPerPixel;

  /// How much of the map on its way is here, in percent, while one is.
  final int? mapPercent;

  /// Every credit due, for the LICENSE page.
  final List<Credit> credits;

  /// The present position window's lines, while it shows.
  final List<String>? presentPosition;

  /// The waypoint status window's point and distance, while it shows.
  final ({String indexText, double? distance})? waypointStatus;

  /// How fast the waypoint status window's point draws near, in km/h, if
  /// known.
  final double? waypointClosingKmh;

  /// The time to the waypoint status window's point, if known.
  final Duration? waypointEte;

  /// Whether the present position is current; the window fades once not.
  final Freshness presentPositionFreshness;

  /// The advisories to show, in the EUFD strip at the top.
  final List<String> advisories;

  /// CLR in the EUFD strip.
  final VoidCallback? onClearAdvisories;

  /// The width of a side column's cell: its widest label, `REVERSE`, and
  /// the key's margins.
  static const double keyWidth = 88;

  /// The number of key slots in each side column.
  static const int columnSlots = 6;

  /// The key lattice, after the MPD's: the side columns' lines a key's
  /// height apart, with this many of those pitches below the last, room
  /// for the bottom row and the windows above it; the MPD has 1.89
  /// (measured on the manual's p.185).
  static const double _rowsBelow = 2.3;

  /// The rows' lines, as many pitches in from each side as on the MPD.
  static const double _columnsInset = 1.4;

  /// The bottom of the side columns' last slot above the display's bottom.
  static const double columnBottom = (_rowsBelow - 0.5) * SoftKey.minHeight;

  /// The depth of the top row's label baseline below the row's top: the
  /// key's margin, a page arrow's room, the label's box, and its ascent.
  static const double _labelBaseline =
      SoftKey.edgeMargin +
      PageArrow.height +
      2 * SoftKey.boxMargin +
      SoftKey.boxWidth +
      labelFontSize * labelAscent;

  /// The height of the bottom row's label baseline above the row's
  /// bottom: the key's margin, the label's box, and its descent.
  static const double _bottomLabelBaseline =
      SoftKey.edgeMargin + SoftKey.boxMargin + SoftKey.boxWidth + 1;

  /// The route menu's preview map's window on a display of [size]: above
  /// the top row, clear of the keys, across the display.
  static Rect previewWindow(Size size) => Rect.fromLTRB(
    SoftKey.edgeMargin,
    SoftKey.edgeMargin,
    size.width - SoftKey.edgeMargin,
    size.height - _topRowBottom - SoftKey.minHeight - SoftKey.edgeMargin,
  );

  /// How far in from the map's edges the preview fits its route, on a
  /// display of [size]: [previewWindow] and a margin inside its frame.
  static EdgeInsets previewPadding(Size size) {
    final window = previewWindow(size);
    const margin = 12.0;
    return EdgeInsets.fromLTRB(
      window.left + margin,
      window.top + margin,
      size.width - window.right + margin,
      size.height - window.bottom + margin,
    );
  }

  /// The top row's height above the display's bottom: just above L1 and
  /// R1.
  static const double _topRowBottom =
      columnBottom + columnSlots * SoftKey.minHeight;

  /// How far the waypoint status window drops behind the present position
  /// window's place.
  static const double _waypointTuck = SoftKey.edgeMargin;

  /// The present position window's bottom above the display's: just above
  /// the bottom row, where the TSD's review window sits.
  static const double _positionWindowBottom =
      SoftKey.minHeight + SoftKey.edgeMargin;

  /// The present position window's top above the display's bottom: its
  /// two lines of label text in its padding and border.
  static const double _positionWindowTop =
      _positionWindowBottom +
      2 * labelFontSize * labelLineHeight +
      2 * _windowPaddingY +
      2 * SoftKey.boxWidth;

  /// How far a drag in the zoom menu goes for one zoom level.
  static const double dragPerZoomLevel = 64;

  /// How far a drag in the brightness menu goes for the whole range.
  static const double dragPerBrightness = columnSlots * SoftKey.minHeight;

  /// How far a drag in the hue menu goes for the whole wheel.
  static const double dragPerHue = columnSlots * SoftKey.minHeight;

  /// A drag menu over the whole column at [edge], titled [title], its face
  /// [scale], sending each vertical drag, up positive, to [onDrag].
  Widget _dragMenu(
    BuildContext context, {
    required _Edge edge,
    required String title,
    required _Scale scale,
    required void Function(double up) onDrag,
  }) => _onSlots(
    edge,
    first: 0,
    count: columnSlots,
    // Its values run to four characters (100%, 360°), inside the scale's
    // padding.
    width: _fitted(context, [scale.top, scale.bottom]) + 2 * SoftKey.edgeMargin,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onDrag(-details.delta.dy),
      onTap: () => onKey(Action.closeMenu),
      child: _SelectionMenu(edge: edge, title: title, child: scale),
    ),
  );

  /// The point menu's [rows], one on each side key's line, each with its
  /// expand key at the right edge. A swipe scrolls them a row at a time,
  /// up toward the last waypoint.
  Widget _pointRows(
    List<PointRow?> rows, {
    required ({int at, int last}) scroll,
  }) => Positioned(
    left: 0,
    right: 0,
    bottom: columnBottom,
    height: columnSlots * SoftKey.minHeight,
    child: _Scroller(
      axis: Axis.vertical,
      // A swipe up brings the later waypoints up.
      direction: AxisDirection.up,
      step: SoftKey.minHeight,
      slots: columnSlots,
      at: scroll.at,
      last: scroll.last,
      forward: Action.scrollPointsForward,
      back: Action.scrollPointsBack,
      onScroll: onKey,
      child: Column(
        children: [
          for (final row in rows)
            SizedBox(
              height: SoftKey.minHeight,
              child: switch (row) {
                (:final index, :final lines, :final display) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPointRow?.call(index),
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          left: SoftKey.edgeMargin,
                        ),
                        child: _PointRowText(
                          lines: lines,
                          expanded: display == KeyDisplay.boxed,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: keyWidth / 2,
                          child: SoftKey(
                            label: expandMark,
                            display: display,
                            alignment: Alignment.centerRight,
                            onPressed: () => onPointInfo?.call(index),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                null => null,
              },
            ),
        ],
      ),
    ),
  );

  /// [child] over [count] slots of the column at [edge], from slot [first]
  /// (0 at the top).
  /// The width of a window fitting [labels], as the TSD's route points
  /// window fits its points: the longest line and most of a character's
  /// width either side.
  static double _fitted(BuildContext context, List<String> labels) {
    final scheme = Theme.of(context).colorScheme;
    final painter = TextPainter(
      text: TextSpan(
        text: 'W',
        style: labelText(ink: scheme.onSurface, paper: scheme.surface),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final character = painter.width;
    painter.dispose();
    final longest = labels
        .expand((label) => label.split('\n'))
        // As wide as the TSD's four-character identifiers, at least.
        .fold(4, (n, line) => math.max(n, line.length));
    return (longest + 2 * 0.9) * character;
  }

  static Widget _onSlots(
    _Edge edge, {
    required int first,
    required int count,
    double width = keyWidth,
    required Widget child,
  }) => Positioned(
    left: edge == _Edge.left ? 0 : null,
    right: edge == _Edge.right ? 0 : null,
    bottom: columnBottom + (columnSlots - first - count) * SoftKey.minHeight,
    width: width,
    height: count * SoftKey.minHeight,
    child: child,
  );

  /// The [edge] row of four key slots across the display's [width], each
  /// centered on its line, with [middle], if any, centered over the second
  /// and third, and [leftMiddle] over the first and second, against the
  /// row's edge.
  Widget _row(
    _RowEdge edge,
    List<SoftKeySpec?> keys, {
    required double width,
    Widget? middle,
    Widget? leftMiddle,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: rowInset(width)),
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Row(
          children: [
            for (final (slot, key) in keys.indexed)
              SizedBox(
                width: rowSlotWidth(width),
                child: switch (key) {
                  final key? => SoftKey(
                    label: key.label,
                    opens: key.opens,
                    display: key.display,
                    // Against the edge its buttons are on.
                    alignment: switch (edge) {
                      _RowEdge.top => Alignment.topCenter,
                      _RowEdge.bottom => Alignment.bottomCenter,
                    },
                    anchor: _rowLabelAnchor(mode, edge, slot),
                    margin: switch ((edge, key.opens)) {
                      // Room for the arrow a page key has, so every
                      // label's text sits at one height.
                      (_RowEdge.top, Opens.nothing) => rowKeyMargin.copyWith(
                        top:
                            rowKeyMargin.top +
                            PageArrow.height +
                            SoftKey.boxMargin,
                      ),
                      _ => rowKeyMargin,
                    },
                    onPressed: () => onKey(key.action),
                  ),
                  null => const SizedBox(height: SoftKey.minHeight),
                },
              ),
          ],
        ),
        ?middle,
        if (leftMiddle != null)
          Positioned(
            left: 0,
            width: 2 * rowSlotWidth(width),
            top: 0,
            bottom: 0,
            child: Align(
              alignment: switch (edge) {
                _RowEdge.top => Alignment.topCenter,
                _RowEdge.bottom => Alignment.bottomCenter,
              },
              child: leftMiddle,
            ),
          ),
      ],
    ),
  );

  /// The width of each of a row's four slots across the display's
  /// [width]: the pitch of their lines.
  static double rowSlotWidth(double width) => width / (2 * _columnsInset + 3);

  /// The space before a row's first slot and after its last.
  static double rowInset(double width) =>
      (_columnsInset - 0.5) * rowSlotWidth(width);

  /// Where the [edge] row's [slot] puts its label on [page]: centered on
  /// its button's line, but in the bottom row the middle two beside
  /// theirs, on the outer side, clear of the command heading between them:
  /// the TSD's exception. B3 keeps it on every page so ROUTE never moves;
  /// B2 only where it is POINT or LICENSE, RTM's page indicator wanting its
  /// arrow centered. B4 starts at its line too, clear of ROUTE.
  static LabelAnchor _rowLabelAnchor(Mode page, _RowEdge edge, int slot) =>
      switch ((page, edge, slot)) {
        (MapMode() || PointMenuMode() || LicenseMode(), _RowEdge.bottom, 1) =>
          LabelAnchor.endsAtCenter,
        (_, _RowEdge.bottom, 2 || 3) => LabelAnchor.startsAtCenter,
        _ => LabelAnchor.aligned,
      };

  /// A row key's margins: slim at the sides, for `POINT` to fit its slot.
  static const rowKeyMargin = EdgeInsets.symmetric(
    horizontal: SoftKey.boxMargin,
    vertical: SoftKey.edgeMargin,
  );

  /// Each key's cell is as wide as its label and its margins, so the
  /// whole label takes the touch, and the map beside a short one too.
  Widget _column(_Edge edge, List<SoftKeySpec?> keys) => Positioned(
    left: edge == _Edge.left ? 0 : null,
    right: edge == _Edge.right ? 0 : null,
    bottom: columnBottom,
    height: columnSlots * SoftKey.minHeight,
    child: Column(
      crossAxisAlignment: switch (edge) {
        _Edge.left => CrossAxisAlignment.start,
        _Edge.right => CrossAxisAlignment.end,
      },
      children: [
        for (final key in keys)
          SizedBox(
            height: SoftKey.minHeight,
            child: switch (key) {
              final key? => IntrinsicWidth(
                child: SoftKey(
                  label: key.label,
                  opens: key.opens,
                  display: key.display,
                  alignment: switch (edge) {
                    _Edge.left => Alignment.centerLeft,
                    _Edge.right => Alignment.centerRight,
                  },
                  bar: switch (edge) {
                    _Edge.left => DisabledBar.left,
                    _Edge.right => DisabledBar.right,
                  },
                  onPressed: () => onKey(key.action),
                ),
              ),
              null => null,
            },
          ),
      ],
    ),
  );

  /// A readout smaller than the labels, as on the TSD.
  static Widget _smallReadout(String text) => _Readout(
    text,
    fontSize: 11.5,
    margin: const EdgeInsets.symmetric(horizontal: SoftKey.edgeMargin),
  );

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode, waypoints: waypoints, offLimits: offLimits);
    return LayoutBuilder(
      builder: (context, constraints) {
        final square = gridSquare(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
        );
        return Stack(
          children: [
            Positioned.fill(child: map),
            if (mapOf(mode).grid == Grid.shown)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _GridPainter(square: square)),
                ),
              ),
            // At the top row's right end, as on the TSD.
            Positioned(
              right: 0,
              bottom: _topRowBottom + SoftKey.minHeight - _labelBaseline,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 2,
                  children: [
                    if (mapPercent case final percent? when percent < 100)
                      _smallReadout('MAP ${'$percent'.padLeft(2)}%'),
                    // Its line resting on the labels' baseline, as on the
                    // TSD. Hidden, it keeps its place, and so the map's.
                    Visibility.maintain(
                      visible:
                          mapOf(mode).grid == Grid.shown &&
                          metersPerPixel != null,
                      child: _smallReadout(
                        gridStatus(square * (metersPerPixel ?? 0) / 1000),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // RTM, PT MENU and LICENSE are pages of their own, RTM's showing
            // the map in its preview window only, and that untouchable.
            if (mode is PointMenuMode ||
                mode is RouteMenuMode ||
                mode is LicenseMode)
              Positioned.fill(
                child: AbsorbPointer(
                  child: CustomPaint(
                    painter: _PageCover(
                      frame: switch (mode) {
                        RouteMenuMode() => previewWindow(constraints.biggest),
                        _ => null,
                      },
                      open: routePreview?.isNotEmpty ?? false,
                      paper: Theme.of(context).colorScheme.surface,
                      ink: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            if ((routeMenu, listScroll) case (final columns?, final scroll?))
              // The routes' names are the top row's keys, T1 to T4.
              Positioned(
                left: rowInset(constraints.maxWidth),
                right: rowInset(constraints.maxWidth),
                top: constraints.maxHeight - _topRowBottom - SoftKey.minHeight,
                child: _RouteMenuBand(
                  columns: columns,
                  scroll: scroll,
                  width: constraints.maxWidth,
                  onPress: onRouteMenu ?? (_) {},
                  onScroll: onKey,
                ),
              ),
            // NEW and DELETE, or YES and NO once a route is chosen, in
            // place of L4 and L5, as on the TSD, YES and NO titled as
            // POINT's are.
            if (mode case RouteMenuMode(:final select, :final deleting))
              _onSlots(
                _Edge.left,
                first: 3,
                count: 2,
                child: _SelectionMenu(
                  edge: _Edge.left,
                  title: switch (deleting) {
                    null => 'RTE',
                    int() => 'DEL',
                  },
                  child: Column(
                    children: [
                      for (final (label, boxed, onPressed)
                          in switch (deleting) {
                            null => [
                              (
                                'NEW',
                                select == RouteSelect.newRoute,
                                () => onKey(Action.selectNewRoute),
                              ),
                              (
                                'DELETE',
                                select == RouteSelect.delete,
                                () => onKey(Action.selectDeleteRoute),
                              ),
                            ],
                            int() => [
                              ('YES', false, onConfirmRouteDelete ?? () {}),
                              (
                                'NO',
                                false,
                                () => onKey(Action.abortRouteDelete),
                              ),
                            ],
                          })
                        SizedBox(
                          height: SoftKey.minHeight,
                          child: SoftKey(
                            label: label,
                            display: boxed
                                ? KeyDisplay.boxed
                                : KeyDisplay.plain,
                            alignment: Alignment.centerLeft,
                            onPressed: onPressed,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if ((pointMenu, listScroll) case (final rows?, final scroll?))
              _pointRows(rows, scroll: scroll),
            if ((routeWindow, listScroll) case (
              (:final title, :final rows),
              final scroll?,
            ))
              _onSlots(
                _Edge.right,
                first: 1,
                count: rows.length - 2 * Shell.peek,
                width: _fitted(context, [
                  for (final row in rows)
                    if (row != null) row.label,
                ]),
                child: _Scroller(
                  axis: Axis.vertical,
                  // The route runs up the window.
                  direction: AxisDirection.down,
                  step: SoftKey.minHeight,
                  slots: rows.length - 2 * Shell.peek,
                  at: scroll.at,
                  last: scroll.last,
                  forward: Action.scrollRouteForward,
                  back: Action.scrollRouteBack,
                  onScroll: onKey,
                  frame: (view) => _SelectionMenu(
                    edge: _Edge.right,
                    title: title,
                    child: view,
                  ),
                  child: Column(
                    children: [
                      for (final row in rows)
                        SizedBox(
                          height: SoftKey.minHeight,
                          child: switch (row) {
                            (
                              :final label,
                              :final display,
                              :final underline,
                              :final position,
                            ) =>
                              SoftKey(
                                label: label,
                                display: display,
                                underline: underline,
                                alignment: Alignment.center,
                                bar: DisabledBar.right,
                                onPressed: () => onRouteSlot?.call(position),
                              ),
                            null => null,
                          },
                        ),
                    ],
                  ),
                ),
              ),
            if (mode case MapMode(:final menu))
              ...switch (menu) {
                OpenMenu.none => [],
                OpenMenu.zoom => [
                  _dragMenu(
                    context,
                    edge: _Edge.right,
                    title: 'ZOOM',
                    scale: const _Scale(top: 'OUT', bottom: 'IN'),
                    onDrag: (up) => onZoom?.call(-up / dragPerZoomLevel),
                  ),
                ],
                OpenMenu.brightness => [
                  // Beside BRIGHT, which opens it.
                  _dragMenu(
                    context,
                    edge: _Edge.left,
                    title: 'BRIGHT',
                    scale: _Scale(
                      top: 'HI',
                      middle: '${(brightness * 100).round()}%',
                      bottom: 'LO',
                    ),
                    onDrag: (up) => onBrightness?.call(up / dragPerBrightness),
                  ),
                ],
                OpenMenu.hue => [
                  // Beside HUE, which opens it.
                  _dragMenu(
                    context,
                    edge: _Edge.left,
                    title: 'HUE',
                    scale: _Scale(
                      top: '',
                      middle: '${hue.round()}°',
                      bottom: '',
                    ),
                    onDrag: (up) => onHue?.call(up / dragPerHue),
                  ),
                ],
              },
            if (mode is LicenseMode)
              // From the top row down to the bottom row, which the page
              // leaves free.
              Positioned(
                left: SoftKey.edgeMargin,
                right: SoftKey.edgeMargin,
                top: constraints.maxHeight - _topRowBottom - SoftKey.minHeight,
                bottom: SoftKey.minHeight,
                child: _Credits(credits),
              ),
            // YES and NO in place of L3 and L4, as on the TSD.
            if (switch (mode) {
                  MapMode(subPage: PointDelete()) => (
                    onConfirmDelete,
                    Action.abortDelete,
                  ),
                  MapMode(
                    subPage: UtilSubPage(format: UtilFormat.deleteMaps),
                  ) =>
                    (onConfirmMapsDelete, Action.closeDeleteMaps),
                  _ => null,
                }
                case (final onYes, final no))
              _onSlots(
                _Edge.left,
                first: 2,
                count: 2,
                child: _SelectionMenu(
                  edge: _Edge.left,
                  title: 'DEL',
                  child: Column(
                    children: [
                      for (final (label, onPressed) in [
                        ('YES', onYes ?? () {}),
                        ('NO', () => onKey(no)),
                      ])
                        SizedBox(
                          height: SoftKey.minHeight,
                          child: SoftKey(
                            label: label,
                            display: KeyDisplay.plain,
                            alignment: Alignment.centerLeft,
                            onPressed: onPressed,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // The top row, just above L1 and R1, in reach of a thumb.
            Positioned(
              left: 0,
              right: 0,
              bottom: _topRowBottom,
              child: _row(
                _RowEdge.top,
                keys.top,
                width: constraints.maxWidth,
                leftMiddle: switch (pointMenuPage(mode, waypoints.length)) {
                  (:final page, :final pages) => IgnorePointer(
                    child: _PageIndicator(
                      page: page,
                      pages: pages,
                      edge: _RowEdge.top,
                    ),
                  ),
                  null => null,
                },
              ),
            ),
            _column(_Edge.left, keys.left),
            _column(_Edge.right, keys.right),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _row(
                _RowEdge.bottom,
                keys.bottom,
                width: constraints.maxWidth,
                leftMiddle: switch (routeMenuPage(mode)) {
                  (:final page, :final pages) => IgnorePointer(
                    child: _PageIndicator(
                      page: page,
                      pages: pages,
                      edge: _RowEdge.bottom,
                    ),
                  ),
                  null => null,
                },
                middle: switch (mode is MapMode ? commandHeading : null) {
                  // Over B2 and B3, it takes the taps that land on it.
                  final heading? => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    // Its border resting on the labels' baseline, as on
                    // the TSD.
                    child: _Readout(
                      headingText(heading),
                      // A little larger than the keys' labels.
                      fontSize: 16,
                      margin: const EdgeInsets.fromLTRB(
                        SoftKey.edgeMargin,
                        0,
                        SoftKey.edgeMargin,
                        _bottomLabelBaseline,
                      ),
                    ),
                  ),
                  null => null,
                },
              ),
            ),
            // Each window at a place of its own, whatever else shows.
            // Just inside B1's slot, as on the TSD, at the present position
            // window's top, its lower edge tucked behind that window's place.
            if (waypointStatus case (:final indexText, :final distance))
              Positioned(
                left: rowInset(constraints.maxWidth),
                bottom: _positionWindowTop - _waypointTuck,
                child: _WaypointStatus(
                  indexText: indexText,
                  distance: distance,
                  closingKmh: waypointClosingKmh,
                  ete: waypointEte,
                ),
              ),
            if (presentPosition case final lines?)
              Positioned(
                left: SoftKey.edgeMargin,
                right: SoftKey.edgeMargin,
                bottom: _positionWindowBottom,
                child: _PositionWindow(
                  lines: lines,
                  freshness: presentPositionFreshness,
                ),
              ),
            // In the present position window's place, free since no
            // sub-page with a status window shows that window, or above
            // the keyboard while one is up.
            if (status case final status?)
              Positioned(
                left: SoftKey.edgeMargin,
                right: SoftKey.edgeMargin,
                bottom: math.max(
                  _positionWindowBottom,
                  MediaQuery.viewInsetsOf(context).bottom + SoftKey.edgeMargin,
                ),
                child: _StatusWindow(
                  status: status,
                  onText: onText ?? (_) => Entry.accepted,
                  onChoice: onChoice ?? (_) {},
                ),
              ),
            if (advisories.isNotEmpty)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _Eufd(
                  lines: advisories,
                  onClear: onClearAdvisories ?? () {},
                ),
              ),
            // Over everything, as the MPD's bezel is.
            if (mapOf(mode).bezel == Bezel.shown)
              const Positioned.fill(
                child: IgnorePointer(child: CustomPaint(painter: _Bezel())),
              ),
          ],
        );
      },
    );
  }
}

/// The EUFD's strip across the top of the display: [lines] of advisories
/// on black, with CLR at its right end to clear them.
class _Eufd extends StatelessWidget {
  const _Eufd({required this.lines, required this.onClear});

  final List<String> lines;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    return ColoredBox(
      color: scheme.surface,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(SoftKey.edgeMargin),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final line in lines) Text(line, style: style)],
              ),
            ),
          ),
          SizedBox(
            width: Shell.keyWidth,
            child: SoftKey(
              label: 'CLR',
              display: KeyDisplay.plain,
              marker: KeyMarker.press,
              alignment: Alignment.centerRight,
              onPressed: onClear,
            ),
          ),
        ],
      ),
    );
  }
}

/// An information window over the map, as the point review and the
/// present position: rounded, and lifted off the map by a shadow.
BoxDecoration _infoWindow(ColorScheme scheme) => BoxDecoration(
  color: scheme.surface,
  border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
  borderRadius: BorderRadius.circular(_StatusWindow.cornerRadius),
  boxShadow: _windowShadow,
);

/// The room between a window's border and its text, as tight as the TSD's,
/// to leave the most map.
const _windowPadding = EdgeInsets.symmetric(
  horizontal: _windowPaddingX,
  vertical: _windowPaddingY,
);

/// The room beside a window's text.
const double _windowPaddingX = 3;

/// The room above and below a window's text: with the room its lines
/// hold, its lines' distance apart, as on the TSD.
const double _windowPaddingY = labelFontSize * labelDescent;

/// The shadow that lifts the status window off the map.
const _windowShadow = [
  BoxShadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 2)),
];

/// The present position window: [lines] in the review window's rounded
/// box, centered, faded like ownpos once the position is
/// [Freshness.stale].
class _PositionWindow extends StatelessWidget {
  const _PositionWindow({required this.lines, required this.freshness});

  final List<String> lines;
  final Freshness freshness;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      heightFactor: 1,
      child: Container(
        padding: _windowPadding,
        decoration: _infoWindow(scheme),
        child: Text(
          lines.join('\n'),
          style: labelText(
            ink: switch (freshness) {
              Freshness.live => scheme.onSurface,
              Freshness.stale => scheme.onSurface.withValues(alpha: 0.5),
            },
            paper: scheme.surface,
          ),
        ),
      ),
    );
  }
}

/// The waypoint status window, as the TSD's: the point's [indexText] and its
/// [distance] in kilometers above the [closingKmh] toward it and the [ete],
/// the numbers larger than the rest.
class _WaypointStatus extends StatelessWidget {
  const _WaypointStatus({
    required this.indexText,
    required this.distance,
    required this.closingKmh,
    required this.ete,
  });

  final String indexText;
  final double? distance;
  final double? closingKmh;
  final Duration? ete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    final large = style.copyWith(fontSize: 19);
    // Fixed columns, blank until known, so the window keeps its size.
    const indexColumns = 3;
    const distanceColumns = 7;
    return Container(
      padding: _windowPadding,
      decoration: _infoWindow(scheme),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(indexText.padRight(indexColumns), style: style),
              // Whole meters under 200 m.
              Text(
                switch (distance) {
                  final km? when km < 0.2 => (km * 1000).round().toString(),
                  final km? => km.toStringAsFixed(1),
                  null => '',
                }.padLeft(distanceColumns),
                style: large,
              ),
              Text(switch (distance) {
                final km? when km < 0.2 => ' M ',
                _? => ' KM',
                null => '   ',
              }, style: style),
            ],
          ),
          // The closing speed right-aligned in three large digits, 0 while
          // unknown; the ETE ending under the distance's last digit, as on
          // the TSD.
          Stack(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(' ' * indexColumns, style: style),
                  Text(' ' * distanceColumns, style: large),
                ],
              ),
              Positioned(
                left: 0,
                child: Text(
                  '${closingKmh?.round() ?? 0}'.padLeft(3),
                  style: large,
                ),
              ),
              if (ete case final ete?)
                Positioned(right: 0, child: Text(eteText(ete), style: large)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A readout in a rounded box, as the TSD draws the command heading and
/// the grid status: [text] at [fontSize], casting no shadow.
class _Readout extends StatelessWidget {
  const _Readout(
    this.text, {
    this.fontSize = 14,
    this.margin = const EdgeInsets.all(SoftKey.edgeMargin),
  });

  final String text;
  final double fontSize;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
        borderRadius: BorderRadius.circular(SoftKey.minHeight),
      ),
      child: Text(
        text,
        style: labelText(
          ink: scheme.onSurface,
          paper: scheme.surface,
        ).copyWith(fontSize: fontSize),
      ),
    );
  }
}

/// The bezel, after the MPD's: a tick where each button's line meets the
/// display edge, and the control area framed.
class _Bezel extends CustomPainter {
  const _Bezel();

  @override
  void paint(Canvas canvas, Size size) {
    final tick = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 3;
    const v = SoftKey.minHeight;
    final top = size.height - Shell._topRowBottom - v;
    final p = Shell.rowSlotWidth(size.width);
    final rows = [
      for (var i = 0; i < Shell.columnSlots; i++)
        size.height - Shell.columnBottom - (Shell.columnSlots - i - 0.5) * v,
    ];
    final columns = [for (var j = 0; j < 4; j++) (Shell._columnsInset + j) * p];
    for (final c in columns) {
      canvas.drawLine(Offset(c, top), Offset(c, top + 14), tick);
      canvas.drawLine(
        Offset(c, size.height),
        Offset(c, size.height - 14),
        tick,
      );
    }
    for (final r in rows) {
      canvas.drawLine(Offset(0, r), Offset(14, r), tick);
      canvas.drawLine(Offset(size.width, r), Offset(size.width - 14, r), tick);
    }
    canvas.drawRect(
      Rect.fromLTRB(0, top, size.width, size.height),
      Paint()
        ..color = const Color(0xDD00FFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Bezel old) => false;
}

/// The display grid: lines [square] apart, one crossing at the center,
/// thin and translucent dark over the map, as on the TSD.
class _GridPainter extends CustomPainter {
  _GridPainter({required this.square});

  final double square;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x4D000000)
      ..strokeWidth = 1;
    final center = size.center(Offset.zero);
    for (var x = center.dx % square; x < size.width; x += square) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = center.dy % square; y < size.height; y += square) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.square != square;
}

/// A list of [slots] entries along [axis], each [step] long, scrolled to
/// [at] of at most [last]: [child] lays out one more entry at each end, out
/// of view. A swipe moves the list with the finger, a flick glides on, and
/// either comes to rest on an entry, sending [forward] for each entry the
/// list moves on and [back] for each it moves back; [direction] is the
/// way along the axis a swipe moves it on. [frame] wraps the list's view,
/// inside the swipe. Any other scroll jumps.
class _Scroller extends StatefulWidget {
  const _Scroller({
    required this.axis,
    required this.direction,
    required this.step,
    required this.slots,
    required this.at,
    required this.last,
    required this.forward,
    required this.back,
    required this.onScroll,
    this.frame = _unframed,
    required this.child,
  });

  final Axis axis;
  final AxisDirection direction;
  final double step;
  final int slots;
  final int at;
  final int last;
  final Action forward;
  final Action back;
  final void Function(Action action) onScroll;
  final Widget Function(Widget view) frame;
  final Widget child;

  static Widget _unframed(Widget view) => view;

  @override
  State<_Scroller> createState() => _ScrollerState();
}

class _ScrollerState extends State<_Scroller>
    with SingleTickerProviderStateMixin {
  /// Where the list is, in entries, between scrolls.
  late double _position = widget.at.toDouble();

  /// The scroll sent for, which [_Scroller.at] reaches once it is applied.
  late int _sent = widget.at;

  late final Ticker _ticker = createTicker(_tick);

  /// The spring that latches a glide onto its entry, in entries.
  static final _latch = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 600,
    ratio: 0.4,
  );

  /// The list's position over time while it moves on its own, and when it
  /// comes to rest.
  double Function(double seconds)? _path;
  double _rest = 0;

  /// How far a swipe along the axis moves the list on, in entries per
  /// pixel.
  double get _perPixel =>
      switch (widget.direction) {
        AxisDirection.down || AxisDirection.right => 1,
        AxisDirection.up || AxisDirection.left => -1,
      } /
      widget.step;

  double _along(Offset offset) => switch (widget.axis) {
    Axis.vertical => offset.dy,
    Axis.horizontal => offset.dx,
  };

  void _moveTo(double position) {
    setState(() => _position = position.clamp(0, widget.last.toDouble()));
    final nearest = _position.round();
    while (_sent != nearest) {
      final on = nearest > _sent;
      _sent += on ? 1 : -1;
      widget.onScroll(on ? widget.forward : widget.back);
    }
  }

  @override
  void didUpdateWidget(_Scroller old) {
    super.didUpdateWidget(old);
    if (widget.at != _sent) {
      _ticker.stop();
      _position = widget.at.toDouble();
      _sent = widget.at;
    }
  }

  void _start(DragStartDetails _) => _ticker.stop();

  void _update(DragUpdateDetails details) =>
      _moveTo(_position + _along(details.delta) * _perPixel);

  void _end(DragEndDetails details) {
    final from = _position;
    final pixelsPerSecond = _along(details.velocity.pixelsPerSecond);
    if (pixelsPerSecond.abs() >= kMinFlingVelocity) {
      // The flick's glide, free until it reaches the entry nearest where it
      // would stop, then latched onto that entry by a spring, overshooting
      // it a little if it comes in fast.
      final glide = ClampingScrollSimulation(
        position: 0,
        velocity: pixelsPerSecond * _perPixel * widget.step,
      );
      double glideAt(double t) => from + glide.x(t) / widget.step;
      final to = glideAt(double.maxFinite).round().clamp(0, widget.last);
      final side = (from - to).sign;
      var latch = 0.0;
      while (!glide.isDone(latch) && (glideAt(latch) - to).sign == side) {
        latch += 0.001;
      }
      final spring = SpringSimulation(
        _latch,
        glideAt(latch),
        to.toDouble(),
        glide.dx(latch) / widget.step,
        tolerance: const Tolerance(distance: 0.005, velocity: 0.05),
      );
      var rest = 0.0;
      while (!spring.isDone(rest)) {
        rest += 0.01;
      }
      _go((t) => t < latch ? glideAt(t) : spring.x(t - latch), latch + rest);
    } else {
      // Settling on the nearest entry.
      final to = from.round();
      const settle = 0.12;
      _go(
        (t) => from + (to - from) * Curves.easeOut.transform(t / settle),
        settle,
      );
    }
  }

  void _go(double Function(double seconds) path, double rest) {
    _path = path;
    _rest = rest;
    _ticker
      ..stop()
      ..start();
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if (t >= _rest) {
      _ticker.stop();
      _moveTo(_path!(_rest).roundToDouble());
    } else {
      _moveTo(_path!(t));
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The list as laid out for [_Scroller.at], moved by how far it is past
    // that, the entry out of view before the first moved off.
    final past = (_position - widget.at) * _perPixel.sign * widget.step;
    final length = (widget.slots + 2) * widget.step;
    final view = ClipRect(
      child: OverflowBox(
        alignment: switch (widget.axis) {
          Axis.vertical => Alignment.topCenter,
          Axis.horizontal => Alignment.centerLeft,
        },
        minHeight: widget.axis == Axis.vertical ? length : null,
        maxHeight: widget.axis == Axis.vertical ? length : null,
        minWidth: widget.axis == Axis.horizontal ? length : null,
        maxWidth: widget.axis == Axis.horizontal ? length : null,
        child: Transform.translate(
          offset: switch (widget.axis) {
            Axis.vertical => Offset(0, past - widget.step),
            Axis.horizontal => Offset(past - widget.step, 0),
          },
          child: widget.child,
        ),
      ),
    );
    return switch (widget.axis) {
      Axis.vertical => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _start,
        onVerticalDragUpdate: _update,
        onVerticalDragEnd: _end,
        child: widget.frame(view),
      ),
      Axis.horizontal => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        child: widget.frame(view),
      ),
    };
  }
}

/// The route menu's routes, [columns] in the top row's slots across
/// [width]: each route's name as the slot's key, sending its place to
/// [onPress], `CURRENT` under the current one, and its numbers in a box
/// below. A swipe across scrolls it a slot at a time.
class _RouteMenuBand extends StatelessWidget {
  const _RouteMenuBand({
    required this.columns,
    required this.scroll,
    required this.width,
    required this.onPress,
    required this.onScroll,
  });

  /// The routes in view, and one more at each end, null past the routes.
  final List<RouteColumn?> columns;
  final ({int at, int last}) scroll;
  final double width;
  final void Function(int index) onPress;
  final void Function(Action action) onScroll;

  /// How far a route's name reaches down its cell: the key's margin, the
  /// label's box and its line.
  static const double _nameHeight =
      SoftKey.edgeMargin +
      2 * (SoftKey.boxWidth + SoftKey.boxMargin) +
      labelFontSize * labelLineHeight;

  /// The height of a route's box: the TSD's six lines, its margins and
  /// its border.
  static const double _pointsHeight =
      6 * 18 + 2 * SoftKey.edgeMargin + 2 * SoftKey.boxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    final style = labelText(ink: ink, paper: scheme.surface);
    final columnWidth = Shell.rowSlotWidth(width);
    return SizedBox(
      // The name, CURRENT under it, and the route's box.
      height: _nameHeight + style.fontSize! * style.height! + _pointsHeight,
      child: _Scroller(
        axis: Axis.horizontal,
        direction: AxisDirection.left,
        step: columnWidth,
        slots: columns.length - 2 * Shell.peek,
        at: scroll.at,
        last: scroll.last,
        forward: Action.scrollRoutesForward,
        back: Action.scrollRoutesBack,
        onScroll: onScroll,
        child: Row(
          children: [
            for (final column in columns) ...[
              SizedBox(
                width: columnWidth,
                child: switch (column) {
                  null => null,
                  // The route's points start just under its name, over
                  // the lower part of the name's cell, which still picks
                  // it, and a tap on them picks it too.
                  final column => Stack(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onPress(column.index),
                        child: Padding(
                          padding: const EdgeInsets.only(top: _nameHeight),
                          child: Column(
                            children: [
                              // As large as the names, as on the TSD.
                              SizedBox(
                                height: style.fontSize! * style.height!,
                                child: column.current
                                    ? Text(
                                        'CURRENT',
                                        style: style,
                                        softWrap: false,
                                      )
                                    : null,
                              ),
                              Container(
                                width: double.infinity,
                                height: _pointsHeight,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: SoftKey.boxMargin,
                                ),
                                padding: const EdgeInsets.all(
                                  SoftKey.edgeMargin,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: ink,
                                    width: SoftKey.boxWidth,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    _StatusWindow.cornerRadius,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final line in column.stats)
                                      Text(line, style: style, softWrap: false),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SoftKey(
                        label: column.name,
                        display: column.display,
                        alignment: Alignment.topCenter,
                        margin: Shell.rowKeyMargin,
                        onPressed: () => onPress(column.index),
                      ),
                    ],
                  ),
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A menu's page indicator, `PAGE` over [page] of [pages], in text
/// smaller than the labels, as on the TSD, in the row at [edge]: in the
/// bottom row its count level with the paging arrows, in the top row
/// `PAGE`.
class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.page,
    required this.pages,
    required this.edge,
  });

  final int page;
  final int pages;
  final _RowEdge edge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: switch (edge) {
        _RowEdge.top => EdgeInsets.only(
          top: Shell.rowKeyMargin.top + PageArrow.height + SoftKey.boxMargin,
        ),
        _RowEdge.bottom => const EdgeInsets.only(bottom: SoftKey.edgeMargin),
      },
      child: Text(
        'PAGE\n$page/$pages',
        textAlign: TextAlign.center,
        style: labelText(
          ink: scheme.onSurface,
          paper: scheme.surface,
        ).copyWith(fontSize: 11.5),
      ),
    );
  }
}

/// A point menu row's [lines]: one line on the page, or, [expanded], in
/// the review window's rounded box, centered on the row's line and free to
/// run past it.
class _PointRowText extends StatelessWidget {
  const _PointRowText({required this.lines, required this.expanded});

  final List<String> lines;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Text(
      lines.join('\n'),
      style: labelText(ink: scheme.onSurface, paper: scheme.surface),
      softWrap: false,
      overflow: TextOverflow.clip,
    );
    return expanded
        ? OverflowBox(
            fit: OverflowBoxFit.deferToChild,
            maxHeight: double.infinity,
            alignment: Alignment.centerLeft,
            child: Container(
              padding: _windowPadding,
              decoration: _infoWindow(scheme),
              child: text,
            ),
          )
        : text;
  }
}

/// The LICENSE page's window: every one of its credits, in a list a swipe
/// scrolls.
class _Credits extends StatelessWidget {
  const _Credits(this.credits);

  final List<Credit> credits;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    // No backdrop: each line's would cover the descenders of the line
    // above, which reach past the font's descent.
    final body = style.copyWith(
      fontWeight: FontWeight.normal,
      backgroundColor: const Color(0x00000000),
    );
    return Container(
      decoration: _infoWindow(scheme),
      padding: _windowPadding,
      child: ListView(
        children: [
          Text('LICENSES', style: style, textAlign: TextAlign.center),
          for (final (:use, :owner, :license, :url) in credits) ...[
            const SizedBox(height: 12),
            Text(use, style: style),
            Text('$owner\n$license\n$url', style: body),
          ],
        ],
      ),
    );
  }
}

/// A side of the screen.
enum _Edge { left, right }

/// The top or bottom row of keys.
enum _RowEdge { top, bottom }

/// A TSD selection menu: [child] in a box attached to the screen's [edge],
/// open on that side, with [title] written down its inner border.
class _SelectionMenu extends StatelessWidget {
  const _SelectionMenu({
    required this.edge,
    required this.title,
    required this.child,
  });

  final _Edge edge;
  final String title;
  final Widget child;

  /// Room to center the title's letters on the border in.
  static const double _titleSpan = 40;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    final side = BorderSide(color: scheme.onSurface, width: SoftKey.boxWidth);
    final titleAt = SoftKey.boxWidth / 2 - _titleSpan / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(
                top: side,
                bottom: side,
                left: edge == _Edge.right ? side : BorderSide.none,
                right: edge == _Edge.left ? side : BorderSide.none,
              ),
            ),
            child: child,
          ),
        ),
        // The title breaks the border it is written down.
        Positioned(
          left: edge == _Edge.right ? titleAt : null,
          right: edge == _Edge.left ? titleAt : null,
          width: _titleSpan,
          top: 0,
          bottom: 0,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final letter in title.split(''))
                  Text(letter, style: style),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A drag menu's face: what a drag up gives at [top], down at [bottom],
/// and the value now, if shown, at [middle].
class _Scale extends StatelessWidget {
  const _Scale({required this.top, required this.bottom, this.middle});

  final String top;
  final String bottom;
  final String? middle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    return Padding(
      padding: const EdgeInsets.all(SoftKey.edgeMargin),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(top, style: style),
          if (middle case final middle?) Text(middle, style: style),
          Text(bottom, style: style),
        ],
      ),
    );
  }
}

/// What became of text entered at a prompt.
enum Entry { accepted, refused }

/// The TSD's status window: a boxed line of text on the background color,
/// or a prompt with a field to type into. A point review's box fits its
/// text, centered, with rounded corners.
class _StatusWindow extends StatefulWidget {
  const _StatusWindow({
    required this.status,
    required this.onText,
    required this.onChoice,
  });

  final Status status;
  final Entry Function(String text) onText;
  final void Function(int choice) onChoice;

  /// The corner radius of a point review's box.
  static const double cornerRadius = 8;

  /// A choice prompt's ink, dimmed a little to set its choices off.
  static Color _dimmed(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.8);

  @override
  State<_StatusWindow> createState() => _StatusWindowState();
}

class _StatusWindowState extends State<_StatusWindow>
    with SingleTickerProviderStateMixin {
  /// A refused entry's shake, run once from the start.
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  /// Sends [text] on; an entry refused shakes the prompt and buzzes,
  /// keeping it open to be fixed.
  void _submit(String text) {
    if (widget.onText(text) == Entry.refused) {
      HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
    }
  }

  /// How far the prompt sits off its place [t] of the way through a
  /// shake: three swings, dying away.
  static double _swing(double t) => math.sin(t * 3 * 2 * math.pi) * 8 * (1 - t);

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final onChoice = widget.onChoice;
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    final window = Container(
      padding: _windowPadding,
      decoration: switch (status) {
        PointReview() => _infoWindow(scheme),
        ChoicePrompt() => BoxDecoration(
          color: scheme.surface,
          border: Border.all(
            color: _StatusWindow._dimmed(scheme),
            width: SoftKey.boxWidth,
          ),
          boxShadow: _windowShadow,
        ),
        TextPrompt() => BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
          boxShadow: _windowShadow,
        ),
      },
      child: switch (status) {
        PointReview(:final text) => Text(text, style: style),
        ChoicePrompt(:final prompt) => Text(
          prompt,
          style: style.copyWith(color: _StatusWindow._dimmed(scheme)),
        ),
        TextPrompt(:final prompt, :final limit, :final initial, :final keys) =>
          Row(
            children: [
              Text(prompt, style: style),
              Expanded(
                child: _PromptField(
                  // A new prompt starts afresh.
                  key: ValueKey(prompt),
                  initial: initial,
                  limit: limit,
                  keys: keys,
                  style: style,
                  onSubmitted: _submit,
                ),
              ),
            ],
          ),
      },
    );
    return switch (status) {
      PointReview() => Center(heightFactor: 1, child: window),
      TextPrompt() => AnimatedBuilder(
        animation: _shake,
        builder: (context, child) => Transform.translate(
          offset: Offset(_swing(_shake.value), 0),
          child: child,
        ),
        child: window,
      ),
      // Beside the prompt, sharing its border, rising from its line.
      ChoicePrompt(:final choices) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          window,
          Transform.translate(
            offset: const Offset(-SoftKey.boxWidth, _Choices.inset),
            child: _Choices(choices: choices, style: style, onChoice: onChoice),
          ),
        ],
      ),
    };
  }
}

/// A choice prompt's [choices] in a box of their own, each a line a tap
/// sends its place to [onChoice], the height of most of a key to take a
/// thumb.
class _Choices extends StatelessWidget {
  const _Choices({
    required this.choices,
    required this.style,
    required this.onChoice,
  });

  final List<String> choices;
  final TextStyle style;
  final void Function(int choice) onChoice;

  /// The height of a choice's line.
  static const double lineHeight = SoftKey.minHeight * 0.75;

  /// How far the box's border sits inside the first and last lines, to hug
  /// their text with a window's margin.
  static const double inset =
      (lineHeight - labelFontSize * labelLineHeight) / 2 -
      _windowPaddingY -
      SoftKey.boxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicWidth(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            top: inset,
            bottom: inset,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(
                  color: scheme.onSurface,
                  width: SoftKey.boxWidth,
                ),
                boxShadow: _windowShadow,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, choice) in choices.indexed)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChoice(i),
                  child: Container(
                    height: lineHeight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: SoftKey.boxWidth + _windowPaddingX,
                    ),
                    alignment: Alignment.centerLeft,
                    child: Text(choice, style: style),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A prompt's text field, holding [initial] at first, taking up to
/// [limit] characters, uppercase, and sending them to [onSubmitted]; the
/// keyboard comes up as it opens.
class _PromptField extends StatefulWidget {
  const _PromptField({
    required this.initial,
    required this.limit,
    required this.keys,
    required this.style,
    required this.onSubmitted,
    super.key,
  });

  final String initial;
  final int limit;
  final PromptKeys keys;
  final TextStyle style;
  final void Function(String text) onSubmitted;

  @override
  State<_PromptField> createState() => _PromptFieldState();
}

class _PromptFieldState extends State<_PromptField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    autofocus: true,
    style: widget.style,
    cursorColor: widget.style.color,
    textCapitalization: TextCapitalization.characters,
    keyboardType: switch (widget.keys) {
      PromptKeys.letters => TextInputType.text,
      PromptKeys.digits => TextInputType.number,
    },
    textInputAction: TextInputAction.done,
    inputFormatters: [
      LengthLimitingTextInputFormatter(widget.limit),
      TextInputFormatter.withFunction(
        (_, value) => value.copyWith(text: value.text.toUpperCase()),
      ),
    ],
    decoration: const InputDecoration.collapsed(hintText: null),
    onSubmitted: widget.onSubmitted,
    // The keyboard stays up until the prompt closes.
    onEditingComplete: () {},
  );
}

/// A page's background over the map, with [frame], if any, outlined on
/// it, and the map showing through the frame while [open].
class _PageCover extends CustomPainter {
  _PageCover({
    required this.frame,
    required this.open,
    required this.paper,
    required this.ink,
  });

  final Rect? frame;
  final bool open;
  final Color paper;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final page = Path()..addRect(Offset.zero & size);
    final outline = switch (frame) {
      final frame? => RRect.fromRectAndRadius(
        frame,
        const Radius.circular(_StatusWindow.cornerRadius),
      ),
      null => null,
    };
    canvas.drawPath(switch (outline) {
      final outline? when open => Path.combine(
        PathOperation.difference,
        page,
        Path()..addRRect(outline),
      ),
      _ => page,
    }, Paint()..color = paper);
    if (outline != null) {
      canvas.drawRRect(
        outline,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = SoftKey.boxWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_PageCover old) =>
      old.frame != frame ||
      old.open != open ||
      old.paper != paper ||
      old.ink != ink;
}
