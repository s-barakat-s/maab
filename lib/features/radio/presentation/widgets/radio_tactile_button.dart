import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';

/// Real transport control layered over a reference-derived blank face.
/// The visible hardware may be smaller than the stable 48dp touch target.
class RadioTactileButton extends StatefulWidget {
  const RadioTactileButton({
    required this.tokens,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 50,
    this.primary = false,
    this.busy = false,
    super.key,
  });

  final RadioVisualTokens tokens;
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final bool primary;
  final bool busy;

  @override
  State<RadioTactileButton> createState() => _RadioTactileButtonState();
}

class _RadioTactileButtonState extends State<RadioTactileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final touchExtent = widget.size < 48 ? 48.0 : widget.size;
    final visibleSize = widget.size * (widget.primary ? .90 : .72);
    final foreground = enabled
        ? widget.primary
              ? widget.tokens.selectedKeyText
              : widget.tokens.keyLettering
        : widget.tokens.keyMuted.withValues(alpha: .72);
    return Tooltip(
      message: widget.semanticLabel,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.semanticLabel,
        onTap: widget.onPressed,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: !enabled ? null : (_) => setState(() => _pressed = true),
          onTapCancel: !enabled ? null : () => setState(() => _pressed = false),
          onTapUp: !enabled
              ? null
              : (_) {
                  setState(() => _pressed = false);
                  widget.onPressed!();
                },
          child: SizedBox.square(
            dimension: touchExtent,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                transform: Matrix4.translationValues(0, _pressed ? 1.6 : 0, 0),
                width: visibleSize,
                height: visibleSize,
                child: RepaintBoundary(
                  child: Opacity(
                    opacity: enabled ? 1 : .48,
                    child: Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        Image.asset(
                          widget.primary
                              ? RadioMaterialAssets.v4TransportGreen
                              : RadioMaterialAssets.v4TransportIvory,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                        Center(
                          child: widget.busy
                              ? SizedBox.square(
                                  dimension: visibleSize * .48,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: foreground.withValues(
                                          alpha: .78,
                                        ),
                                      ),
                                      Icon(
                                        Icons.close_rounded,
                                        size: visibleSize * .25,
                                        color: foreground,
                                      ),
                                    ],
                                  ),
                                )
                              : Icon(
                                  widget.icon,
                                  size:
                                      visibleSize *
                                      (widget.primary ? .43 : .38),
                                  color: foreground,
                                  shadows: [
                                    Shadow(
                                      color: widget.primary
                                          ? Colors.black.withValues(alpha: .38)
                                          : Colors.white.withValues(alpha: .55),
                                      offset: const Offset(0, .8),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
