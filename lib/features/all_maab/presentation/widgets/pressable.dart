import 'package:flutter/material.dart';

/// A button that sinks a little under the finger.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.label,
    required this.onTap,
    required this.child,
    this.onLongPress,
    super.key,
  });

  /// Read by screen readers in place of what is drawn.
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? .97 : 1,
        duration: Duration(milliseconds: _down ? 90 : 200),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}
