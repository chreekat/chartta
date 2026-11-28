import 'package:flutter/material.dart' hide Action;

import '../modes/mode.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and [mode]'s soft
/// keys are drawn over its edges: a left and a right column, and a bottom
/// row ending at the bottom right corner. A key press sends the key's
/// action to [onKey]. [status], if any, shows in a window above the
/// bottom row.
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    this.status,
    super.key,
  });

  final Mode mode;
  final String? status;
  final Widget map;
  final void Function(Action action) onKey;

  /// The width of a soft key's cell.
  static const double keyWidth = 104;

  /// How far the columns start below the top edge.
  static const double columnTop = 72;

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode);
    return Stack(
      children: [
        Positioned.fill(child: map),
        Positioned(
          left: 0,
          top: columnTop,
          width: keyWidth,
          child: Column(
            children: [
              for (final key in keys.left)
                SoftKey(
                  label: key.label,
                  display: key.display,
                  alignment: Alignment.centerLeft,
                  onPressed: () => onKey(key.action),
                ),
            ],
          ),
        ),
        Positioned(
          right: 0,
          top: columnTop,
          width: keyWidth,
          child: Column(
            children: [
              for (final key in keys.right)
                SoftKey(
                  label: key.label,
                  display: key.display,
                  alignment: Alignment.centerRight,
                  onPressed: () => onKey(key.action),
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
                    display: key.display,
                    alignment: Alignment.bottomCenter,
                    onPressed: () => onKey(key.action),
                  ),
                ),
            ],
          ),
        ),
        if (status case final text?)
          Positioned(
            left: SoftKey.edgeMargin,
            right: SoftKey.edgeMargin,
            bottom: SoftKey.minHeight,
            child: _StatusWindow(text: text),
          ),
      ],
    );
  }
}

/// The TSD's status window: a boxed line of text on the background color.
class _StatusWindow extends StatelessWidget {
  const _StatusWindow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(SoftKey.edgeMargin),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: SoftKey.boxWidth),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}
