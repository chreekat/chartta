import 'package:flutter/material.dart';

import '../modes/mode.dart';

/// A TSD-style soft key: an uppercase fixed-width label at the screen edge
/// on a backdrop exactly the size of its glyphs, drawn as [display] says:
/// boxed with a hair of margin, or in inverse video. A key under the finger
/// is inverse too. The hit area is the whole cell.
class SoftKey extends StatefulWidget {
  const SoftKey({
    required this.label,
    required this.display,
    required this.alignment,
    required this.onPressed,
    this.value,
    super.key,
  });

  final String label;

  /// A multi-state key's current option, shown boxed below [label].
  final String? value;
  final KeyDisplay display;

  /// Where the label sits in the key's cell: against its screen edge.
  final Alignment alignment;
  final VoidCallback onPressed;

  /// The minimum height a gloved thumb can hit without looking (DESIGN.md).
  static const double minHeight = 56;

  /// The margin between the label and its box, on each side.
  static const double boxMargin = 2;

  /// The width of the box's line.
  static const double boxWidth = 2;

  /// The space between the key's box and the screen edge.
  static const double edgeMargin = 8;

  @override
  State<SoftKey> createState() => _SoftKeyState();
}

class _SoftKeyState extends State<SoftKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inverse = _pressed || widget.display == KeyDisplay.inverse;
    final label = _Glyphs(
      text: widget.label,
      boxed: widget.display == KeyDisplay.boxed,
      inverse: inverse,
      scheme: scheme,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: SoftKey.minHeight),
        padding: const EdgeInsets.all(SoftKey.edgeMargin),
        alignment: widget.alignment,
        child: switch (widget.value) {
          null => label,
          final value => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: switch (widget.alignment.x) {
              < 0 => CrossAxisAlignment.start,
              > 0 => CrossAxisAlignment.end,
              _ => CrossAxisAlignment.center,
            },
            children: [
              label,
              _Glyphs(text: value, boxed: true, inverse: false, scheme: scheme),
            ],
          ),
        },
      ),
    );
  }
}

/// A key's uppercase text on a backdrop the size of its glyphs, boxed with
/// a hair of margin or in inverse video.
class _Glyphs extends StatelessWidget {
  const _Glyphs({
    required this.text,
    required this.boxed,
    required this.inverse,
    required this.scheme,
  });

  final String text;
  final bool boxed;
  final bool inverse;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final (ink, paper) = inverse
        ? (scheme.surface, scheme.onSurface)
        : (scheme.onSurface, scheme.surface);
    return Container(
      padding: const EdgeInsets.all(SoftKey.boxMargin),
      decoration: BoxDecoration(
        color: boxed || inverse ? paper : Colors.transparent,
        // Present but invisible when unboxed, so a box never moves the label.
        border: Border.all(
          color: boxed ? ink : Colors.transparent,
          width: SoftKey.boxWidth,
        ),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: ink,
          backgroundColor: paper,
          // The backdrop is the line box, so the line is the glyphs.
          height: 0.95,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
    );
  }
}
