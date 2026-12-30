import 'package:flutter/painting.dart';

/// The size of label text.
const double labelFontSize = 14;

/// How far a line of label text reaches above its baseline, in multiples
/// of [labelFontSize]: Chartta Mono's ascent.
const double labelAscent = 0.832;

/// How far a line of label text reaches below its baseline, in multiples
/// of [labelFontSize]: Chartta Mono's descent.
const double labelDescent = 0.118;

/// The height of a line of label text, in multiples of [labelFontSize].
const double labelLineHeight = labelAscent + labelDescent;

/// The one style of all text the chrome draws over the map: soft keys,
/// the status window, waypoint labels. [ink] on a backdrop of [paper] the
/// size of the glyphs (DESIGN.md, Visual).
TextStyle labelText({required Color ink, required Color paper}) => TextStyle(
  fontFamily: 'Chartta Mono',
  fontSize: labelFontSize,
  fontWeight: FontWeight.bold,
  color: ink,
  backgroundColor: paper,
  // The backdrop is the line box: the font's own, which holds its glyphs,
  // accented capitals included.
  height: labelLineHeight,
  leadingDistribution: TextLeadingDistribution.proportional,
);
