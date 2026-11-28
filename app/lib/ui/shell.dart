import 'package:flutter/widgets.dart' hide Action;

import '../modes/mode.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and [mode]'s soft
/// keys are drawn over its edges: a right column, and a bottom row ending
/// at the bottom right corner. A key press sends the key's action to
/// [onKey].
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    super.key,
  });

  final Mode mode;
  final Widget map;
  final void Function(Action action) onKey;

  /// The width of a soft key's cell.
  static const double keyWidth = 104;

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode);
    return Stack(
      children: [
        Positioned.fill(child: map),
        Positioned(
          right: 0,
          top: 72,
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
      ],
    );
  }
}
