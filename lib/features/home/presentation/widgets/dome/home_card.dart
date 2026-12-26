import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// A quiet card that settles slightly under the finger.
class HomeCard extends StatefulWidget {
  const HomeCard({
    required this.child,
    this.onTap,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Read instead of the content of the card.
  final String? semanticLabel;

  static const radius = BorderRadius.all(Radius.circular(28));

  @override
  State<HomeCard> createState() => _HomeCardState();
}

class _HomeCardState extends State<HomeCard> {
  bool _pressed = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final enabled = widget.onTap != null;
    return Semantics(
      button: enabled,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      onTap: widget.semanticLabel != null ? widget.onTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: enabled ? (_) => _press(true) : null,
        onTapUp: enabled ? (_) => _press(false) : null,
        onTapCancel: enabled ? () => _press(false) : null,
        child: AnimatedScale(
          scale: _pressed ? .975 : 1,
          duration: Duration(milliseconds: _pressed ? 90 : 260),
          curve: Curves.easeOutCubic,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: style.card,
              borderRadius: HomeCard.radius,
              boxShadow: style.cardShadow,
              border: style.dark ? Border.all(color: style.line) : null,
            ),
            child: ClipRRect(
              borderRadius: HomeCard.radius,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
