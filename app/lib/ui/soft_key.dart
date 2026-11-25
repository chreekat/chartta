import 'package:flutter/material.dart';

/// A TSD-style soft key: an uppercase fixed-width label at the screen edge
/// on a backdrop exactly the size of its glyphs, boxed with a hair of margin
/// while [active], inverted while pressed. The hit area is the whole cell.
class SoftKey extends StatefulWidget {
  const SoftKey({
    required this.label,
    required this.active,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool active;
  final VoidCallback onPressed;

  /// The minimum height a gloved thumb can hit without looking (DESIGN.md).
  static const double minHeight = 56;

  /// The margin between the label and its box, on each side.
  static const double boxMargin = 2;

  @override
  State<SoftKey> createState() => _SoftKeyState();
}

class _SoftKeyState extends State<SoftKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (ink, paper) = _pressed
        ? (scheme.surface, scheme.onSurface)
        : (scheme.onSurface, scheme.surface);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: SoftKey.minHeight),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.all(SoftKey.boxMargin),
          decoration: BoxDecoration(
            color: widget.active || _pressed ? paper : Colors.transparent,
            border: widget.active ? Border.all(color: ink, width: 2) : null,
          ),
          child: Text(
            widget.label.toUpperCase(),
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
        ),
      ),
    );
  }
}
