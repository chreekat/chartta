import 'package:flutter/material.dart';

import '../modes/mode.dart';
import 'label_text.dart';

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
    this.opens = Opens.nothing,
    super.key,
  });

  final String label;

  /// A key that opens a sub-page carries a [PageArrow] above its label.
  final Opens opens;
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
    final boxed = widget.display == KeyDisplay.boxed;
    final inverse = _pressed || widget.display == KeyDisplay.inverse;
    final (ink, paper) = inverse
        ? (scheme.surface, scheme.onSurface)
        : (scheme.onSurface, scheme.surface);
    final label = Text(
      widget.label.toUpperCase(),
      style: labelText(ink: ink, paper: paper),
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
        child: Container(
          padding: const EdgeInsets.all(SoftKey.boxMargin),
          decoration: BoxDecoration(
            color: switch (widget.opens) {
              _ when inverse => paper,
              Opens.nothing when boxed => paper,
              // A sub-page key's box shows the map between arrow and label.
              _ => Colors.transparent,
            },
            // Present but invisible when unboxed, so a box never moves the label.
            border: Border.all(
              color: boxed ? ink : Colors.transparent,
              width: SoftKey.boxWidth,
            ),
          ),
          child: switch (widget.opens) {
            Opens.nothing => label,
            Opens.subPage => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: switch (widget.alignment.x) {
                < 0 => CrossAxisAlignment.start,
                > 0 => CrossAxisAlignment.end,
                _ => CrossAxisAlignment.center,
              },
              children: [
                PageArrow(ink: ink, paper: paper),
                const SizedBox(height: SoftKey.boxMargin),
                label,
              ],
            ),
          },
        ),
      ),
    );
  }
}

/// The right-facing arrow above a sub-page key's label: an [ink] shaft and
/// head outlined in [paper].
class PageArrow extends StatelessWidget {
  const PageArrow({required this.ink, required this.paper, super.key});

  final Color ink;
  final Color paper;

  static const Size size = Size(20, 10);

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: size,
    painter: _PageArrowPainter(ink: ink, paper: paper),
  );
}

class _PageArrowPainter extends CustomPainter {
  _PageArrowPainter({required this.ink, required this.paper});

  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final tip = Offset(size.width - 2, mid);
    final path = Path()
      ..moveTo(2, mid)
      ..lineTo(tip.dx, tip.dy)
      ..moveTo(tip.dx - mid + 1, 1)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - mid + 1, size.height - 1);
    for (final (color, width) in [(paper, 5.0), (ink, 2.0)]) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.square,
      );
    }
  }

  @override
  bool shouldRepaint(_PageArrowPainter old) =>
      old.ink != ink || old.paper != paper;
}
