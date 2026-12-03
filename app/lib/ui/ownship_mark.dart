import 'package:flutter/material.dart';

/// The phone's position on the map: an ink dot.
class OwnshipSymbol extends StatelessWidget {
  const OwnshipSymbol({super.key});

  /// The dot's diameter.
  static const double size = 12;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}
