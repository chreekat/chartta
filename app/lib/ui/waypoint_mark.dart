import 'package:flutter/material.dart';

import '../modes/mode.dart' show KeyDisplay;
import 'label_text.dart';

/// How a waypoint is drawn on the map: a ring at its position and its
/// label beside it, in the soft keys' ink on their paper.
abstract final class WaypointMark {
  /// The side of the square the ring is drawn in: about half ownpos's
  /// width, as on the TSD.
  static const double symbolSize = 10;

  /// The box the label is laid out in, its left edge at the waypoint.
  static const Size labelSize = Size(96, 18);
}

/// A waypoint's symbol: a bold ink ring around the background color.
class WaypointSymbol extends StatelessWidget {
  const WaypointSymbol({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.surface,
        border: Border.all(color: scheme.onSurface, width: 3.25),
      ),
    );
  }
}

/// A waypoint's label, on a backdrop the size of its glyphs, drawn as
/// [display] says.
class WaypointLabel extends StatelessWidget {
  const WaypointLabel({
    required this.text,
    this.display = KeyDisplay.plain,
    super.key,
  });

  final String text;
  final KeyDisplay display;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (ink, paper) = switch (display) {
      KeyDisplay.inverse => (scheme.surface, scheme.onSurface),
      KeyDisplay.plain ||
      KeyDisplay.boxed ||
      KeyDisplay.partial ||
      KeyDisplay.disabled => (scheme.onSurface, scheme.surface),
    };
    return Padding(
      padding: const EdgeInsets.only(left: WaypointMark.symbolSize / 2 + 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: labelText(ink: ink, paper: paper),
        ),
      ),
    );
  }
}
