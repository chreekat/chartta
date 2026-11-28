import 'package:flutter/widgets.dart' hide Action;

import '../modes/mode.dart';
import 'soft_key.dart';

/// The TSD shell of DESIGN.md: [map] fills the display, and the right
/// column of [mode]'s soft keys is drawn over its edge. A key press sends
/// the key's action to [onKey].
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
              for (final key in keys)
                SoftKey(
                  label: key.label,
                  display: key.display,
                  alignment: Alignment.centerRight,
                  onPressed: () => onKey(key.action),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
