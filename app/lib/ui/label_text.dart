import 'package:flutter/painting.dart';

/// The size of label text.
const double labelFontSize = 14;

/// The height of a line of label text, in multiples of [labelFontSize].
const double labelLineHeight = 1.15;

/// The one style of all text the chrome draws over the map: soft keys,
/// the status window, waypoint labels. [ink] on a backdrop of [paper] the
/// size of the glyphs (DESIGN.md, Visual).
TextStyle labelText({required Color ink, required Color paper}) => TextStyle(
  fontFamily: 'monospace',
  fontSize: labelFontSize,
  fontWeight: FontWeight.bold,
  color: ink,
  backgroundColor: paper,
  // The backdrop is the line box, so the line is the glyphs, diacritics
  // over capitals included (Å, Ä, Ö).
  height: labelLineHeight,
  leadingDistribution: TextLeadingDistribution.proportional,
);
