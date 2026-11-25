import 'package:flutter/material.dart';

/// A TSD-style soft key: an uppercase fixed-width label at the screen edge,
/// boxed while [active], filled while pressed.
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

  @override
  State<SoftKey> createState() => _SoftKeyState();
}

class _SoftKeyState extends State<SoftKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    final background = Theme.of(context).colorScheme.surface;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: SoftKey.minHeight),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: _pressed ? foreground : Colors.transparent,
          border: widget.active
              ? Border.all(color: foreground, width: 2)
              : null,
        ),
        child: Text(
          widget.label.toUpperCase(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: _pressed ? background : foreground,
          ),
        ),
      ),
    );
  }
}
