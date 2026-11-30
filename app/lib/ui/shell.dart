import 'package:flutter/material.dart' hide Action;
import 'package:flutter/services.dart';

import '../modes/mode.dart';
import '../points/waypoint.dart' show freeTextLimit;
import 'label_text.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and [mode]'s soft
/// keys are drawn over its edges: a left and a right column of slots
/// filled top down, above a bottom row ending at the bottom right corner. A key press sends the key's
/// action to [onKey]. [status], if any, shows in a window above the
/// bottom row, or above the keyboard while one is up; free text entered
/// at its prompt goes to [onFreeText]. While the zoom menu is open, a drag
/// in it zooms by [onZoom], and a tap in it closes it.
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    this.status,
    this.onFreeText,
    this.onZoom,
    super.key,
  });

  final Mode mode;
  final Status? status;
  final Widget map;
  final void Function(Action action) onKey;
  final void Function(String text)? onFreeText;

  /// Zoom levels to zoom in by; negative zooms out.
  final void Function(double levels)? onZoom;

  /// The width of a soft key's cell.
  static const double keyWidth = 104;

  /// The number of key slots in each side column.
  static const int columnSlots = 6;

  /// The space between a side column's last slot and the bottom row.
  static const double columnGap = 32;

  /// How far a drag in the zoom menu goes for one zoom level.
  static const double dragPerZoomLevel = 64;

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode);
    return Stack(
      children: [
        Positioned.fill(child: map),
        if (mode case MapMode(zoomMenu: ZoomMenu.open)) ...[
          Positioned(
            right: 0,
            bottom: SoftKey.minHeight + columnGap,
            width: keyWidth,
            height: columnSlots * SoftKey.minHeight,
            child: _ZoomMenu(
              onZoom: (dy) => onZoom?.call(-dy / dragPerZoomLevel),
              onTap: () => onKey(Action.closeMenu),
            ),
          ),
        ],
        Positioned(
          left: 0,
          bottom: SoftKey.minHeight + columnGap,
          width: keyWidth,
          height: columnSlots * SoftKey.minHeight,
          child: Column(
            children: [
              for (final key in keys.left)
                SizedBox(
                  height: SoftKey.minHeight,
                  child: SoftKey(
                    label: key.label,
                    opens: key.opens,
                    display: key.display,
                    alignment: Alignment.centerLeft,
                    onPressed: () => onKey(key.action),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 0,
          bottom: SoftKey.minHeight + columnGap,
          width: keyWidth,
          height: columnSlots * SoftKey.minHeight,
          child: Column(
            children: [
              for (final key in keys.right)
                SizedBox(
                  height: SoftKey.minHeight,
                  child: SoftKey(
                    label: key.label,
                    opens: key.opens,
                    display: key.display,
                    alignment: Alignment.centerRight,
                    onPressed: () => onKey(key.action),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Row(
            children: [
              for (final key in keys.bottom)
                SizedBox(
                  width: keyWidth,
                  child: SoftKey(
                    label: key.label,
                    opens: key.opens,
                    display: key.display,
                    alignment: Alignment.bottomCenter,
                    onPressed: () => onKey(key.action),
                  ),
                ),
            ],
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

/// The zoom selection menu: a box in place of the right column, open to
/// the screen's edge. A vertical
/// drag in it sends how far it moved, down positive, to [onZoom]; a tap in
/// it goes to [onTap].
class _ZoomMenu extends StatelessWidget {
  const _ZoomMenu({required this.onZoom, required this.onTap});

  final void Function(double dy) onZoom;
  final VoidCallback onTap;

  /// Room to center the title's letters on the border in.
  static const double _titleSpan = 40;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    final side = BorderSide(color: scheme.onSurface, width: SoftKey.boxWidth);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onZoom(details.delta.dy),
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              padding: const EdgeInsets.all(SoftKey.edgeMargin),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: side, left: side, bottom: side),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('IN', style: style),
                  Text('OUT', style: style),
                ],
              ),
            ),
          ),
          // The menu's title, down its inner border, which it breaks.
          Positioned(
            left: SoftKey.boxWidth / 2 - _titleSpan / 2,
            width: _titleSpan,
            top: 0,
            bottom: 0,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final letter in 'ZOOM'.split(''))
                    Text(letter, style: style),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The TSD's status window: a boxed line of text on the background color,
/// or a prompt with a field to type into.
class _StatusWindow extends StatelessWidget {
  const _StatusWindow({required this.status, required this.onFreeText});

  final Status status;
  final void Function(String text) onFreeText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = labelText(ink: scheme.onSurface, paper: scheme.surface);
    return Container(
      padding: const EdgeInsets.all(SoftKey.edgeMargin),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
      ),
      child: switch (status) {
        StatusLine(:final text) => Text(text, style: style),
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
  }
}
