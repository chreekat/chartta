import 'package:flutter/material.dart' hide Action;
import 'package:flutter/services.dart';

import '../geo/geo.dart';
import '../map/brightness.dart';
import '../modes/mode.dart';
import '../points/waypoint.dart' show freeTextLimit;
import 'label_text.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and [mode]'s soft
/// keys are drawn over its edges: a left and a right column of slots above
/// a bottom row ending at the bottom right corner. A key press sends the
/// key's action to [onKey]. [status], if any, shows in a window above the
/// bottom row, or above the keyboard while one is up; free text entered
/// at its prompt goes to [onFreeText]. While the zoom menu is open, a drag
/// in it zooms by [onZoom], and a tap in it closes it. In DEL format, YES
/// calls [onConfirmDelete]. [routeWindow], if any, shows over R2 to R5, a
/// press on a row sending its route position to [onRouteSlot].
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    this.status,
    this.onFreeText,
    this.onZoom,
    this.brightness = initialBrightness,
    this.onBrightness,
    this.onConfirmDelete,
    this.routeWindow,
    this.onRouteSlot,
    this.commandHeading,
    super.key,
  });

  final Mode mode;
  final Status? status;
  final Widget map;
  final void Function(Action action) onKey;
  final void Function(String text)? onFreeText;

  /// Zoom levels to zoom in by; negative zooms out.
  final void Function(double levels)? onZoom;

  /// The map's brightness, shown in the brightness menu.
  final double brightness;

  /// How much brighter to draw the map; negative is darker.
  final void Function(double delta)? onBrightness;
  final VoidCallback? onConfirmDelete;
  final ({String title, List<RouteRow?> rows})? routeWindow;
  final void Function(int position)? onRouteSlot;

  /// The true bearing to the point navigation heads to, if known.
  final double? commandHeading;

  /// The width of a soft key's cell.
  static const double keyWidth = 104;

  /// The number of key slots in each side column.
  static const int columnSlots = 6;

  /// The space between a side column's last slot and the bottom row.
  static const double columnGap = 32;

  /// How far a drag in the zoom menu goes for one zoom level.
  static const double dragPerZoomLevel = 64;

  /// How far a drag in the brightness menu goes from the dimmest to full.
  static const double dragPerBrightness = columnSlots * SoftKey.minHeight;

  /// A drag menu over the whole right column, titled [title], its face
  /// [scale], sending each vertical drag, up positive, to [onDrag].
  Widget _dragMenu({
    required String title,
    required _Scale scale,
    required void Function(double up) onDrag,
  }) => _onSlots(
    _Edge.right,
    first: 0,
    count: columnSlots,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onDrag(-details.delta.dy),
      onTap: () => onKey(Action.closeMenu),
      child: _SelectionMenu(edge: _Edge.right, title: title, child: scale),
    ),
  );

  /// [child] over [count] slots of the column at [edge], from slot [first]
  /// (0 at the top).
  static Widget _onSlots(
    _Edge edge, {
    required int first,
    required int count,
    required Widget child,
  }) => Positioned(
    left: edge == _Edge.left ? 0 : null,
    right: edge == _Edge.right ? 0 : null,
    bottom:
        SoftKey.minHeight +
        columnGap +
        (columnSlots - first - count) * SoftKey.minHeight,
    width: keyWidth,
    height: count * SoftKey.minHeight,
    child: child,
  );

  /// The column of [keys] at [edge], an empty slot for each null.
  Widget _column(_Edge edge, List<SoftKeySpec?> keys) => _onSlots(
    edge,
    first: 0,
    count: columnSlots,
    child: Column(
      children: [
        for (final key in keys)
          SizedBox(
            height: SoftKey.minHeight,
            child: switch (key) {
              final key? => SoftKey(
                label: key.label,
                opens: key.opens,
                display: key.display,
                alignment: switch (edge) {
                  _Edge.left => Alignment.centerLeft,
                  _Edge.right => Alignment.centerRight,
                },
                onPressed: () => onKey(key.action),
              ),
              null => null,
            },
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode);
    return Stack(
      children: [
        Positioned.fill(child: map),
        if (routeWindow case (:final title, :final rows))
          _onSlots(
            _Edge.right,
            first: 1,
            count: rows.length,
            child: _RouteSwipe(
              onScroll: onKey,
              child: _SelectionMenu(
                edge: _Edge.right,
                title: title,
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
                              onPressed: () => onRouteSlot?.call(position),
                            ),
                          null => null,
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (mode case MapMode(:final menu))
          ...switch (menu) {
            OpenMenu.none => [],
            OpenMenu.zoom => [
              _dragMenu(
                title: 'ZOOM',
                scale: const _Scale(top: 'IN', bottom: 'OUT'),
                onDrag: (up) => onZoom?.call(up / dragPerZoomLevel),
              ),
            ],
            OpenMenu.brightness => [
              _dragMenu(
                title: 'BRT',
                scale: _Scale(
                  top: 'HI',
                  middle: '${(brightness * 100).round()}%',
                  bottom: 'LO',
                ),
                onDrag: (up) => onBrightness?.call(
                  up / dragPerBrightness * (1 - minBrightness),
                ),
              ),
            ],
          },
        // YES and NO in place of L3 and L4, as on the TSD.
        if (mode case MapMode(subPage: PointDelete()))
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
                    ('YES', onConfirmDelete ?? () {}),
                    ('NO', () => onKey(Action.abortDelete)),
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
        _column(_Edge.left, keys.left),
        _column(_Edge.right, keys.right),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Row(
            children: [
              for (final (slot, key) in keys.bottom.indexed)
                Expanded(
                  child: switch (key) {
                    final key? => SoftKey(
                      label: key.label,
                      opens: key.opens,
                      display: key.display,
                      // B2's and B3's labels make room for the command heading.
                      alignment: switch (slot) {
                        1 => const Alignment(-0.5, 1),
                        2 => const Alignment(0.5, 1),
                        _ => Alignment.bottomCenter,
                      },
                      onPressed: () => onKey(key.action),
                    ),
                    null => const SizedBox(height: SoftKey.minHeight),
                  },
                ),
            ],
          ),
        ),
        if (commandHeading case final heading?)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(child: _CommandHeading(degrees: heading)),
            ),
          ),
        if (status case final status?)
          Positioned(
            left: SoftKey.edgeMargin,
            right: SoftKey.edgeMargin,
            bottom: SoftKey.minHeight + MediaQuery.viewInsetsOf(context).bottom,
            child: _StatusWindow(
              status: status,
              onFreeText: onFreeText ?? (_) {},
            ),
          ),
      ],
    );
  }
}

/// The command heading, in a rounded box, a little larger than the keys'
/// labels, as the TSD draws it between B2 and B3.
class _CommandHeading extends StatelessWidget {
  const _CommandHeading({required this.degrees});

  final double degrees;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      // Level with the keys' labels.
      margin: const EdgeInsets.all(SoftKey.edgeMargin),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
        borderRadius: BorderRadius.circular(SoftKey.minHeight),
      ),
      child: Text(
        headingText(degrees),
        style: labelText(
          ink: scheme.onSurface,
          paper: scheme.surface,
        ).copyWith(fontSize: 16),
      ),
    );
  }
}

/// Turns vertical swipes over [child] into route scrolls sent to
/// [onScroll], one per slot's height swiped: down scrolls toward the
/// route's end, as the route runs up the window.
class _RouteSwipe extends StatefulWidget {
  const _RouteSwipe({required this.onScroll, required this.child});

  final void Function(Action action) onScroll;
  final Widget child;

  @override
  State<_RouteSwipe> createState() => _RouteSwipeState();
}

class _RouteSwipeState extends State<_RouteSwipe> {
  /// How far the swipe has gone since its last scroll, down positive.
  double _travel = 0;

  void _swipe(DragUpdateDetails details) {
    _travel += details.delta.dy;
    while (_travel.abs() >= SoftKey.minHeight) {
      final down = _travel > 0;
      widget.onScroll(
        down ? Action.scrollRouteForward : Action.scrollRouteBack,
      );
      _travel -= down ? SoftKey.minHeight : -SoftKey.minHeight;
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: (_) => _travel = 0,
    onVerticalDragUpdate: _swipe,
    child: widget.child,
  );
}

/// A side of the screen.
enum _Edge { left, right }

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

/// The TSD's status window: a boxed line of text on the background color,
/// or a prompt with a field to type into. A point review's box fits its
/// text, centered, with rounded corners, lifted off the map by a shadow.
class _StatusWindow extends StatelessWidget {
  const _StatusWindow({required this.status, required this.onFreeText});

  final Status status;
  final void Function(String text) onFreeText;

  /// The corner radius of a point review's box.
  static const double cornerRadius = 8;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    final window = Container(
      padding: const EdgeInsets.all(SoftKey.edgeMargin),
      decoration: switch (status) {
        PointReview() => BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
          borderRadius: BorderRadius.circular(cornerRadius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        StatusLine() || FreeTextPrompt() => BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
        ),
      },
      child: switch (status) {
        StatusLine(:final text) ||
        PointReview(:final text) => Text(text, style: style),
        FreeTextPrompt(:final ident) => Row(
          children: [
            Text('$ident FREE:', style: style),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                autofocus: true,
                style: style,
                cursorColor: scheme.onSurface,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(freeTextLimit),
                  TextInputFormatter.withFunction(
                    (_, value) =>
                        value.copyWith(text: value.text.toUpperCase()),
                  ),
                ],
                decoration: const InputDecoration.collapsed(hintText: null),
                onSubmitted: onFreeText,
              ),
            ),
          ],
        ),
      },
    );
    return switch (status) {
      PointReview() => Center(heightFactor: 1, child: window),
      StatusLine() || FreeTextPrompt() => window,
    };
  }
}
