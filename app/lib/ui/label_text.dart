import 'package:flutter/painting.dart';

/// The one style of all text the chrome draws over the map: soft keys,
/// the status window, waypoint labels. [ink] on a backdrop of [paper] the
/// size of the glyphs (DESIGN.md, Visual).
TextStyle labelText({required Color ink, required Color paper}) => TextStyle(
  fontFamily: 'monospace',
  fontSize: 14,
  fontWeight: FontWeight.bold,
  color: ink,
  backgroundColor: paper,
  // The backdrop is the line box, so the line is the glyphs.
  height: 0.95,
  leadingDistribution: TextLeadingDistribution.even,
);
