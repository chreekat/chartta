import 'package:flutter/widgets.dart';

import '../modes/mode.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and the right
/// column of [mode]'s soft keys is drawn over its edge. A key press reports
/// its position through [onKey].
class Shell extends StatelessWidget {
  const Shell({
    required this.mode,
    required this.map,
    required this.onKey,
    super.key,
  });

  final Mode mode;
  final Widget map;
  final void Function(int index) onKey;

  @override
  Widget build(BuildContext context) {
    final keys = softKeys(mode);
    return Stack(
      children: [
        Positioned.fill(child: map),
        Positioned(
          right: 0,
          top: 72,
          width: 104,
          child: Column(
            children: [
              for (final (index, key) in keys.indexed)
                SoftKey(
                  label: key.label,
                  display: key.display,
                  alignment: Alignment.centerRight,
                  onPressed: () => onKey(index),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
