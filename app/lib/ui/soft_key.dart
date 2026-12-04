import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../modes/mode.dart';
import 'label_text.dart';

/// A TSD-style soft key: an uppercase fixed-width label at the screen edge
/// on a backdrop exactly the size of its glyphs, drawn as [display] says:
/// boxed with a hair of margin, or in inverse video. The hit area is the
/// whole cell.
class SoftKey extends StatelessWidget {
  const SoftKey({
    required this.label,
    required this.display,
    required this.alignment,
    required this.onPressed,
    this.opens = Opens.nothing,
    this.underline = Underline.none,
    this.marker = KeyMarker.none,
    this.margin = const EdgeInsets.all(SoftKey.edgeMargin),
    this.anchor = LabelAnchor.aligned,
    this.bar = DisabledBar.none,
    super.key,
  });

  final String label;

  /// A key that opens a sub-page carries a [PageArrow] above its label.
  final Opens opens;
  final KeyDisplay display;
  final Underline underline;
  final KeyMarker marker;

  /// Where the label sits in the key's cell: against its screen edge.
  final Alignment alignment;

  /// The space between the label's box and the cell's edges.
  final EdgeInsets margin;

  /// Where the label sits against the cell's center, its button's line.
  final LabelAnchor anchor;

  /// Where the label keeps room for the bar of [KeyDisplay.disabled].
  final DisabledBar bar;
  final VoidCallback onPressed;

  /// The minimum height a gloved thumb can hit without looking (DESIGN.md).
  static const double minHeight = 56;

  /// The margin between the label and its box, on each side.
  static const double boxMargin = 2;

  /// The width of the box's line.
  static const double boxWidth = 2.5;

  /// The space between the key's box and the screen edge.
  static const double edgeMargin = 8;

  /// How far a label's text sits inside its box's outer edge.
  static const double _textInset = boxWidth + boxMargin;

  /// The label as text, in [ink] on [paper].
  Text _text(Color ink, Color paper) => Text(
    label.toUpperCase(),
    // A label of several lines has them against the edge.
    textAlign: switch (alignment.x) {
      > 0 => TextAlign.right,
      < 0 => TextAlign.left,
      _ => TextAlign.center,
    },
    style: labelText(ink: ink, paper: paper).copyWith(
      decoration: switch (underline) {
        Underline.none => null,
        Underline.underlined => TextDecoration.underline,
      },
      decorationColor: ink,
      decorationThickness: 2,
    ),
  );

  /// [box] with the room [bar] asks for beside it, the bar drawn in [ink]
  /// there when [barred].
  Widget _withBar({
    required Color ink,
    required bool barred,
    required Widget box,
  }) {
    final drawn = Container(
      width: boxWidth,
      color: barred ? ink : Colors.transparent,
    );
    return switch (bar) {
      DisabledBar.none => box,
      DisabledBar.left || DisabledBar.right => IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (bar == DisabledBar.left) ...[
              drawn,
              const SizedBox(width: boxMargin),
            ],
            box,
            if (bar == DisabledBar.right) ...[
              const SizedBox(width: boxMargin),
              drawn,
            ],
          ],
        ),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final boxed = switch (display) {
      KeyDisplay.boxed || KeyDisplay.partial => true,
      KeyDisplay.plain || KeyDisplay.inverse || KeyDisplay.disabled => false,
    };
    final inverse = display == KeyDisplay.inverse;
    final (ink, paper) = switch ((inverse, display)) {
      (true, _) => (scheme.surface, scheme.onSurface),
      (false, KeyDisplay.partial) => (
        scheme.onSurface.withValues(alpha: 0.6),
        scheme.surface,
      ),
      (false, _) => (scheme.onSurface, scheme.surface),
    };
    final face = switch (label) {
      pagingBack => PagingArrow(
        direction: AxisDirection.left,
        ink: ink,
        paper: paper,
      ),
      pagingForward => PagingArrow(
        direction: AxisDirection.right,
        ink: ink,
        paper: paper,
      ),
      _ => _text(ink, paper),
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: SoftKey.minHeight),
        padding: margin,
        alignment: alignment,
        // Painted past the cell's edge if it must; the cell keeps the touch.
        // A label runs past its cell rather than breaking.
        child: OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          maxWidth: double.infinity,
          alignment: alignment,
          // The text's edge on the line, its box's margin and line past it.
          child: Transform.translate(
            offset: switch (anchor) {
              LabelAnchor.aligned => Offset.zero,
              LabelAnchor.endsAtCenter => const Offset(_textInset, 0),
              LabelAnchor.startsAtCenter => const Offset(-_textInset, 0),
            },
            child: FractionalTranslation(
              translation: switch (anchor) {
                LabelAnchor.aligned => Offset.zero,
                LabelAnchor.endsAtCenter => const Offset(-0.5, 0),
                LabelAnchor.startsAtCenter => const Offset(0.5, 0),
              },
              child: _withBar(
                ink: ink,
                barred: display == KeyDisplay.disabled,
                box: Container(
                  padding: switch (opens) {
                    Opens.nothing => const EdgeInsets.all(SoftKey.boxMargin),
                    Opens.subPage => EdgeInsets.zero,
                  },
                  decoration: BoxDecoration(
                    // A box leaves the map showing around the label's own backdrop.
                    color: inverse ? paper : Colors.transparent,
                    // Present but invisible when unboxed, so a box never moves the label.
                    border: Border.all(
                      color: boxed ? ink : Colors.transparent,
                      width: SoftKey.boxWidth,
                    ),
                  ),
                  child: switch (opens) {
                    Opens.nothing => switch (marker) {
                      KeyMarker.none => face,
                      KeyMarker.press => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PressChevron(ink: ink),
                          const SizedBox(width: SoftKey.boxMargin),
                          face,
                        ],
                      ),
                    },
                    Opens.subPage => IntrinsicWidth(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              SoftKey.boxMargin,
                              SoftKey.boxMargin,
                              SoftKey.boxMargin,
                              0,
                            ),
                            child: PageArrow(ink: ink),
                          ),
                          // The map shows between arrow and label.
                          const SizedBox(height: SoftKey.boxMargin),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              SoftKey.boxMargin,
                              0,
                              SoftKey.boxMargin,
                              SoftKey.boxMargin,
                            ),
                            child: face,
                          ),
                        ],
                      ),
                    ),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a key's label sits against its cell's center.
enum LabelAnchor {
  /// Where the key's alignment puts it.
  aligned,

  /// Left of the center, its text's right edge on it.
  endsAtCenter,

  /// Right of the center, its text's left edge on it.
  startsAtCenter,
}

/// The side of a key's label that keeps room for the bar marking it
/// disabled, its screen edge's.
enum DisabledBar { none, left, right }

/// A mark beside a key's label.
enum KeyMarker {
  none,

  /// A thin chevron before the label, pointing at the key: a key that is
  /// not at a display edge, where nothing else says it can be pressed.
  press,
}

/// The thin left-pointing chevron of [KeyMarker.press], in [ink], as tall
/// as a label.
class _PressChevron extends StatelessWidget {
  const _PressChevron({required this.ink});

  final Color ink;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 6,
    height: 14,
    child: CustomPaint(painter: _ChevronPainter(ink)),
  );
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(size.width, 0)
      ..lineTo(0, size.height / 2)
      ..lineTo(size.width, size.height),
    Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  @override
  bool shouldRepaint(_ChevronPainter old) => old.ink != ink;
}

/// A paging key's label, drawn as the MPD's hollow arrow; see
/// [PagingArrow].
const pagingBack = '⇦', pagingForward = '⇨';

/// The MPD's paging arrow: a hollow arrow pointing [direction], about as
/// tall as a label's capitals, its outline in [ink] around [paper].
class PagingArrow extends StatelessWidget {
  const PagingArrow({
    required this.direction,
    required this.ink,
    required this.paper,
    super.key,
  });

  final AxisDirection direction;
  final Color ink;
  final Color paper;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(26, 14),
    painter: _PagingArrowPainter(direction: direction, ink: ink, paper: paper),
  );
}

class _PagingArrowPainter extends CustomPainter {
  _PagingArrowPainter({
    required this.direction,
    required this.ink,
    required this.paper,
  });

  final AxisDirection direction;
  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h) = (size.width, size.height);
    final neck = w - h * 0.75;
    // Pointing right; mirrored to point left.
    final path = Path()
      ..moveTo(0, h * 0.3)
      ..lineTo(neck, h * 0.3)
      ..lineTo(neck, 0)
      ..lineTo(w, h / 2)
      ..lineTo(neck, h)
      ..lineTo(neck, h * 0.7)
      ..lineTo(0, h * 0.7)
      ..close();
    if (direction == AxisDirection.left) {
      canvas
        ..translate(w, 0)
        ..scale(-1, 1);
    }
    canvas
      ..drawPath(path, Paint()..color = paper)
      ..drawPath(
        path,
        Paint()
          ..color = ink
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.miter,
      );
  }

  @override
  bool shouldRepaint(_PagingArrowPainter old) =>
      old.direction != direction || old.ink != ink || old.paper != paper;
}

/// The right-facing arrow above a sub-page key's label, as wide as the
/// label: an [ink] shaft and small head.
class PageArrow extends StatelessWidget {
  const PageArrow({required this.ink, super.key});

  final Color ink;

  /// The height of the head, which the arrow is drawn in.
  static const double height = 8;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.fromHeight(height),
    painter: _PageArrowPainter(ink: ink),
  );
}

class _PageArrowPainter extends CustomPainter {
  _PageArrowPainter({required this.ink});

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final tip = Offset(size.width - 1, mid);
    final head = mid - 1;
    final path = Path()
      ..moveTo(1, mid)
      ..lineTo(tip.dx, tip.dy)
      ..moveTo(tip.dx - head, mid - head)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - head, mid + head);
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_PageArrowPainter old) => old.ink != ink;
}
