import 'package:flutter/widgets.dart';

/// The monochrome UI scheme: one ink on one paper, plus a dim ink.
abstract final class Chrome {
  static const ink = Color(0xFF000000);
  static const paper = Color(0xFFFFFFFF);
  static const dim = Color(0xFF8A8A8A);

  static const text = TextStyle(
    fontFamily: 'monospace',
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: ink,
  );
}
