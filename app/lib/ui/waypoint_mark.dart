import 'package:flutter/material.dart';

/// How a waypoint is drawn on the map: a ring at its position and its
/// ident beside it, in the soft keys' ink on their paper.
abstract final class WaypointMark {
  /// The side of the square the ring is drawn in.
  static const double symbolSize = 14;

  /// The box the label is laid out in, its left edge at the waypoint.
  static const Size labelSize = Size(72, 18);
}

/// A waypoint's symbol: an ink ring outlined in paper.
class WaypointSymbol extends StatelessWidget {
  const WaypointSymbol({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: scheme.onSurface, width: 3),
        boxShadow: [BoxShadow(color: scheme.surface, spreadRadius: 1)],
      ),
    );
  }
}

/// A waypoint's ident, on a backdrop the size of its glyphs.
class WaypointLabel extends StatelessWidget {
  const WaypointLabel({required this.ident, super.key});

  final String ident;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: WaypointMark.symbolSize / 2 + 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          ident,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: scheme.onSurface,
            backgroundColor: scheme.surface,
            height: 0.95,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ),
    );
  }
}
