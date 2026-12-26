import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';

/// A piece of a page at one instant of a movement. Invisible pieces are not
/// painted and cannot be touched.
class AdhanPiece extends StatelessWidget {
  const AdhanPiece({
    required this.child,
    this.opacity = 1,
    this.offset = Offset.zero,
    this.scale = 1,
    this.alignment = Alignment.center,
    super.key,
  });

  final double opacity, scale;
  final Offset offset;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: opacity < .5,
    child: Opacity(
      opacity: AdhanCurve.unit(opacity),
      child: Transform(
        alignment: alignment,
        transform: Matrix4.translationValues(offset.dx, offset.dy, 0)
          ..scaleByDouble(scale, scale, 1, 1),
        child: child,
      ),
    ),
  );
}

/// Plays once from the old value to the new one whenever [value] changes.
class AdhanChange<T> extends StatefulWidget {
  const AdhanChange({
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 550),
    this.animate = true,
    super.key,
  });

  final T value;
  final Duration duration;

  /// False: [value] itself is moving, show it as it is.
  final bool animate;
  final Widget Function(T from, T to, double progress) builder;

  @override
  State<AdhanChange<T>> createState() => _AdhanChangeState<T>();
}

class _AdhanChangeState<T> extends State<AdhanChange<T>>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late T _from = widget.value;

  @override
  void didUpdateWidget(AdhanChange<T> old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    if (widget.animate) {
      _from = old.value;
      _controller.forward(from: 0);
    } else {
      _from = widget.value;
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (_, _) => widget.builder(_from, widget.value, _controller.value),
  );
}

/// One line that dips out and comes back when its words change.
class AdhanLine extends StatelessWidget {
  const AdhanLine(
    this.text, {
    required this.style,
    this.animate = true,
    super.key,
  });

  final String text;
  final TextStyle style;
  final bool animate;

  @override
  Widget build(BuildContext context) => AdhanChange<String>(
    value: text,
    animate: animate,
    duration: const Duration(milliseconds: 440),
    builder: (from, to, t) => Opacity(
      opacity: from == to ? 1 : AdhanCurve.smooth((2 * t - 1).abs()),
      child: Text(
        t < .5 ? from : to,
        style: style,
        textAlign: TextAlign.center,
        maxLines: 1,
      ),
    ),
  );
}

/// Digits that roll one by one. [progress] 0 shows [from], 1 shows [to].
class AdhanDigits extends StatelessWidget {
  const AdhanDigits({
    required this.from,
    required this.to,
    required this.progress,
    required this.style,
    this.toStyle,
    super.key,
  });

  final String from, to;
  final double progress;
  final TextStyle style;

  /// When the new number is written in another size.
  final TextStyle? toStyle;

  @override
  Widget build(BuildContext context) {
    final after = toStyle ?? style;
    final Widget digits;
    if (from == to || progress >= 1) {
      digits = _row(to, after);
    } else if (progress <= 0) {
      digits = _row(from, style);
    } else if (from.length != to.length) {
      digits = Opacity(
        opacity: AdhanCurve.smooth((2 * progress - 1).abs()),
        child: progress < .5 ? _row(from, style) : _row(to, after),
      );
    } else {
      final t = AdhanCurve.smooth(progress),
          move = (style.fontSize ?? 14) * .42;
      digits = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < to.length; i++)
            if (from[i] == to[i])
              Text(to[i], style: after)
            else
              Stack(
                children: [
                  AdhanPiece(
                    opacity: 1 - t * 1.7,
                    offset: Offset(0, -t * move),
                    child: Text(from[i], style: style),
                  ),
                  AdhanPiece(
                    opacity: t * 1.7 - .7,
                    offset: Offset(0, (1 - t) * move),
                    child: Text(to[i], style: after),
                  ),
                ],
              ),
        ],
      );
    }
    return Semantics(
      label: to,
      excludeSemantics: true,
      child: Directionality(textDirection: TextDirection.ltr, child: digits),
    );
  }

  static Widget _row(String text, TextStyle style) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [for (final digit in text.split('')) Text(digit, style: style)],
  );
}
