import 'package:flutter/material.dart';

/// The phone's position on the map: a dot in the TSD's ownship blue.
class OwnshipSymbol extends StatelessWidget {
  const OwnshipSymbol({super.key});

  /// The TSD's ownship blue, sampled from the DCS AH-64D's display.
  static const Color blue = Color(0xFF2CF0EC);

  /// The dot's diameter.
  static const double size = 12;

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(shape: BoxShape.circle, color: blue),
  );
}
