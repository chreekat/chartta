import 'package:flutter/widgets.dart';

import 'chrome.dart';

/// Whether a soft key's option is on; a boxed label means active.
enum KeyState { active, inactive, unavailable }

/// A TSD bezel key: uppercase fixed-width label, boxed when active, filled
/// while pressed, dimmed when unavailable. Reaches the screen edge, 56 dp tall.
class SoftKey extends StatefulWidget {
  const SoftKey({
    super.key,
    required this.label,
    required this.state,
    required this.onPressed,
  });

  final String label;
  final KeyState state;
  final VoidCallback onPressed;

  static const double height = 56;
  static const double width = 80;

  @override
  State<SoftKey> createState() => _SoftKeyState();
}

class _SoftKeyState extends State<SoftKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final unavailable = widget.state == KeyState.unavailable;
    final ink = unavailable ? Chrome.dim : Chrome.ink;
    final foreground = _pressed ? Chrome.paper : ink;
    final background = _pressed ? ink : Chrome.paper;
    return Semantics(
      button: true,
      toggled: widget.state == KeyState.active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: unavailable ? null : (_) => setState(() => _pressed = true),
        onTapUp: unavailable ? null : (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: unavailable ? null : widget.onPressed,
        child: Container(
          width: SoftKey.width,
          height: SoftKey.height,
          color: background,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(
                color: widget.state == KeyState.active
                    ? foreground
                    : background,
                width: 2,
              ),
            ),
            child: Text(
              widget.label.toUpperCase(),
              style: Chrome.text.copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
