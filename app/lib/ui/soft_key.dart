import 'dart:math' as math;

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

  /// The cell edge that carries the bar of [KeyDisplay.disabled].
  final DisabledBar bar;
  final VoidCallback onPressed;

  /// The minimum height a gloved thumb can hit without looking.
  static const double minHeight = 56;

  /// The margin between the label and its box, on each side.
  static const double boxMargin = 1;

  /// The width of the box's line.
  static const double boxWidth = 2.5;

  /// The space between the key's box and the screen edge.
  static const double edgeMargin = 8;

  /// How far a label's text sits inside its box's outer edge.
  static const double _textInset = boxWidth + boxMargin;

  /// The room a line of label text holds above its capitals and below its
  /// baseline: Chartta Mono centers its capitals in the line.
  static const double _lineRoom = labelFontSize * labelDescent;

  /// How far a data entry's box reaches past its value's line, above and
  /// below.
  static const double _entryOverhang = _textInset - _lineRoom;

  /// The width of the bar marking a disabled key.
  static const double _barWidth = 5;

  /// [text] in [ink] on [paper], underlined unless [boxed]: the box takes
  /// the underline's place.
  Text _line(String text, Color ink, Color paper, {required bool boxed}) =>
      Text(
        text.toUpperCase(),
        // A label of several lines has them against the edge.
        textAlign: _textAlign,
        style: labelText(ink: ink, paper: paper).copyWith(
          decoration: switch ((underline, boxed)) {
            (Underline.underlined, false) => TextDecoration.underline,
            _ => null,
          },
          decorationColor: ink,
          decorationThickness: 2,
        ),
      );

  TextAlign get _textAlign => switch (alignment.x) {
    > 0 => TextAlign.right,
    < 0 => TextAlign.left,
    _ => TextAlign.center,
  };

  /// The label as text. A data entry key's, a name ending in `>` over a
  /// value, has the value against the same edge as the name, set below it
  /// by room for its box; boxed while [KeyDisplay.entering], the box
  /// hugging the value and overhanging the edge, as on the TSD (DCS AH-64D
  /// manual, p. 169). The box never overlaps the name, and never moves the
  /// text.
  Widget _text(Color ink, Color paper, {required bool boxed}) {
    final lines = label.split('\n');
    if (lines.length < 2 || !lines.first.endsWith('>')) {
      return _line(label, ink, paper, boxed: boxed);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: switch (alignment.x) {
        > 0 => CrossAxisAlignment.end,
        < 0 => CrossAxisAlignment.start,
        _ => CrossAxisAlignment.center,
      },
      children: [
        _line(lines.first, ink, paper, boxed: boxed),
        Padding(
          // The box's line between the glyphs, a margin off either.
          padding: const EdgeInsets.only(
            top: _entryOverhang + SoftKey.boxMargin - _lineRoom,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _line(lines.skip(1).join('\n'), ink, paper, boxed: boxed),
              if (display == KeyDisplay.entering)
                Positioned.fill(
                  left: -_textInset,
                  right: -_textInset,
                  top: -_entryOverhang,
                  bottom: -_entryOverhang,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: ink, width: SoftKey.boxWidth),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final boxed = switch (display) {
      KeyDisplay.boxed || KeyDisplay.partial => true,
      KeyDisplay.plain ||
      KeyDisplay.inverse ||
      KeyDisplay.disabled ||
      KeyDisplay.entering => false,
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
      pagingUp => PagingArrow(
        direction: AxisDirection.up,
        ink: ink,
        paper: paper,
        size: PagingArrow.short,
      ),
      pagingDown => PagingArrow(
        direction: AxisDirection.down,
        ink: ink,
        paper: paper,
        size: PagingArrow.short,
      ),
      centerMark => Crosshairs(ink: ink, paper: paper),
      expandMark => PagingArrow(
        direction: AxisDirection.left,
        ink: ink,
        paper: paper,
        size: PagingArrow.short,
      ),
      _ => _text(ink, paper, boxed: boxed),
    };
    final style = labelText(ink: ink, paper: paper);
    final lineHeight = style.fontSize! * style.height!;
    final cell = Container(
      constraints: const BoxConstraints(minHeight: SoftKey.minHeight),
      padding: margin,
      alignment: alignment,
      // Painted past the cell's edge if it must; the cell keeps the touch.
      // A label runs past its cell rather than breaking.
      child: OverflowBox(
        fit: OverflowBoxFit.deferToChild,
        maxWidth: double.infinity,
        maxHeight: double.infinity,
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
            child: Container(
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
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: switch (bar) {
        DisabledBar.none => cell,
        DisabledBar.left || DisabledBar.right => Stack(
          children: [
            cell,
            if (display == KeyDisplay.disabled)
              Positioned(
                left: bar == DisabledBar.left ? 0 : null,
                right: bar == DisabledBar.right ? 0 : null,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    width: _barWidth,
                    // As tall as the label's box.
                    height:
                        ('\n'.allMatches(label).length + 1) * lineHeight +
                        2 * _textInset,
                    color: ink,
                  ),
                ),
              ),
          ],
        ),
      },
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

/// The edge of a key's cell, its screen edge, flush with which a bar
/// marks it disabled.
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

/// A centering key's face: a ring with a tick out from it on each side,
/// in [ink], hollow: [paper] only inside the ring.
class Crosshairs extends StatelessWidget {
  const Crosshairs({required this.ink, required this.paper, super.key});

  final Color ink;
  final Color paper;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(24),
    painter: _CrosshairsPainter(ink: ink, paper: paper),
  );
}

class _CrosshairsPainter extends CustomPainter {
  const _CrosshairsPainter({required this.ink, required this.paper});

  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final ring = outer * 0.55;
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas
      ..drawCircle(center, ring, Paint()..color = paper)
      ..drawCircle(center, ring, paint);
    for (final direction in [
      const Offset(1, 0),
      const Offset(-1, 0),
      const Offset(0, 1),
      const Offset(0, -1),
    ]) {
      canvas.drawLine(
        center + direction * (ring * 0.4),
        center + direction * outer,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CrosshairsPainter old) =>
      old.ink != ink || old.paper != paper;
}

/// The MPD's paging arrow: a hollow arrow pointing [direction], about as
/// tall as a label's capitals, its outline in [ink] around [paper].
class PagingArrow extends StatelessWidget {
  const PagingArrow({
    required this.direction,
    required this.ink,
    required this.paper,
    this.size = const Size(26, 14),
    super.key,
  });

  final AxisDirection direction;
  final Color ink;
  final Color paper;
  final Size size;

  /// The size of the TSD's expand and route scroll arrows: a paging arrow
  /// with a short shaft.
  static const short = Size(17, 14);

  @override
  Widget build(BuildContext context) => CustomPaint(
    // [size] lies along [direction].
    size: axisDirectionToAxis(direction) == Axis.horizontal
        ? size
        : size.flipped,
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
    // Drawn along x, then turned to [direction].
    final (w, h) = axisDirectionToAxis(direction) == Axis.horizontal
        ? (size.width, size.height)
        : (size.height, size.width);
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
    switch (direction) {
      case AxisDirection.right:
        break;
      case AxisDirection.left:
        canvas
          ..translate(w, 0)
          ..scale(-1, 1);
      case AxisDirection.up:
        canvas
          ..translate(0, w)
          ..rotate(-math.pi / 2);
      case AxisDirection.down:
        canvas
          ..translate(h, 0)
          ..rotate(math.pi / 2);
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
