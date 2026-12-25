import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';

final _digits = RegExp(r'\d+(?:[:.]\d+)*');

/// Text whose numbers are set in the numbers face of the app.
class RadioText extends StatelessWidget {
  const RadioText(
    this.text,
    this.style, {
    this.align,
    this.maxLines,
    super.key,
  });

  final String text;
  final TextStyle style;
  final TextAlign? align;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final match in _digits.allMatches(text)) {
      if (match.start > at) {
        spans.add(TextSpan(text: text.substring(at, match.start)));
      }
      spans.add(TextSpan(text: match.group(0), style: RadioLook.digits(style)));
      at = match.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      textAlign: align,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// «109 إذاعة»، «4 إذاعات».
String radioCountLabel(int count) => switch (count) {
  0 => 'لا إذاعات',
  1 => 'إذاعة واحدة',
  2 => 'إذاعتان',
  >= 3 && <= 10 => '$count إذاعات',
  _ => '$count إذاعة',
};

/// Sinks a little under the finger and comes back softly.
class RadioPressable extends StatefulWidget {
  const RadioPressable({
    required this.child,
    required this.onTap,
    this.label,
    this.onLongPress,
    this.sink = .09,
    this.dim = 0,
    this.selected,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? label;

  /// How much smaller, and how much fainter, while pressed.
  final double sink, dim;
  final bool? selected;

  @override
  State<RadioPressable> createState() => _RadioPressableState();
}

class _RadioPressableState extends State<RadioPressable>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final _curve = CurvedAnimation(
    parent: _press,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void dispose() {
    _curve.dispose();
    _press.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    widget.onTap?.call();
    // A quick tap still shows the whole gesture.
    await _press.forward();
    if (mounted) await _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget child = widget.child;
    if (widget.dim > 0) {
      child = FadeTransition(
        opacity: Tween(begin: 1.0, end: 1 - widget.dim).animate(_curve),
        child: child,
      );
    }
    if (widget.sink > 0) {
      child = ScaleTransition(
        scale: Tween(begin: 1.0, end: 1 - widget.sink).animate(_curve),
        child: child,
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: enabled ? (_) => _press.forward() : null,
        onTapCancel: enabled ? () => _press.reverse() : null,
        onTap: enabled ? _tap : null,
        onLongPress: widget.onLongPress,
        child: child,
      ),
    );
  }
}

/// A round 46 px button.
class RadioRoundButton extends StatelessWidget {
  const RadioRoundButton({
    required this.label,
    required this.onTap,
    required this.child,
    this.background,
    this.size = 46,
    this.selected,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final Color? background;
  final double size;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: RadioPressable(
      label: label,
      onTap: onTap,
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: background ?? RadioLook.of(context).fill,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

/// The favourite heart: an outline that fills with red.
class RadioHeart extends StatefulWidget {
  const RadioHeart({
    required this.on,
    required this.color,
    this.size = 20,
    super.key,
  });

  final bool on;
  final Color color;
  final double size;

  @override
  State<RadioHeart> createState() => _RadioHeartState();
}

class _RadioHeartState extends State<RadioHeart>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 200),
    value: widget.on ? 1 : 0,
  );

  @override
  void didUpdateWidget(RadioHeart old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) widget.on ? _fill.forward() : _fill.reverse();
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _fill,
    builder: (context, _) {
      final red = (_fill.value * 2.6).clamp(0.0, 1.0);
      final beat = _fill.status == AnimationStatus.forward
          ? .55 + .45 * Curves.easeOutBack.transform(_fill.value)
          : 1.0;
      return Transform.scale(
        scale: beat,
        child: Stack(
          children: [
            Opacity(
              opacity: 1 - red,
              child: RadioIcon(
                RadioGlyph.heart,
                color: widget.color,
                size: widget.size,
              ),
            ),
            Opacity(
              opacity: red,
              child: RadioIcon(
                RadioGlyph.heart,
                color: RadioLook.heart,
                size: widget.size,
                filled: true,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Back, a centred title, and one optional action.
class RadioPageHeader extends StatelessWidget {
  const RadioPageHeader({
    required this.metrics,
    required this.title,
    required this.onBack,
    this.action,
    this.color,
    this.onSky = false,
    super.key,
  });

  final RadioMetrics metrics;
  final String title;
  final VoidCallback onBack;
  final Widget? action;
  final Color? color;
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final tone = color ?? look.text;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20 + metrics.padding.left,
        metrics.headerTop,
        20 + metrics.padding.right,
        0,
      ),
      child: SizedBox(
        height: RadioMetrics.headerHeight,
        child: Row(
          children: [
            RadioRoundButton(
              label: 'رجوع',
              onTap: onBack,
              background: onSky ? look.skyFill : null,
              child: RadioIcon(RadioGlyph.back, color: tone),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title, style: look.serif(21, color: tone)),
                  ),
                ),
              ),
            ),
            SizedBox.square(dimension: 46, child: action),
          ],
        ),
      ),
    );
  }
}

/// A list that dissolves under the page header instead of being cut by it.
class RadioListFade extends StatelessWidget {
  const RadioListFade({required this.child, this.from = 0, super.key});

  final Widget child;

  /// Nothing shows above this; 14 px below it everything does.
  final double from;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) {
      final height = rect.height < from + 15 ? from + 15 : rect.height;
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0x00000000), Color(0xFF000000)],
        stops: [from / height, (from + 14) / height],
      ).createShader(rect);
    },
    child: child,
  );
}

/// The small lit world that stands for a section.
class RadioDisc extends StatelessWidget {
  const RadioDisc(this.tint, {this.size = 36, super.key});

  final RadioTint tint;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DiscPainter(tint, RadioLook.of(context).dark),
  );
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter(this.tint, this.dark);

  final RadioTint tint;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final centre = Offset(r, r);
    final circle = Rect.fromCircle(center: centre, radius: r);
    if (!dark) {
      canvas
        ..drawCircle(
          centre.translate(0, 4),
          r - 3,
          Paint()
            ..color = tint.mid.withValues(alpha: .30)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        )
        ..drawCircle(
          centre,
          r,
          Paint()
            ..shader = RadialGradient(
              center: Alignment.bottomCenter,
              radius: 1,
              colors: [tint.pale, tint.light, tint.mid],
              stops: const [0, .38, .90],
            ).createShader(circle),
        );
      return;
    }
    // A world at night: dark body, a thin crescent of its own light below.
    final light = Color.lerp(tint.light, tint.pale, .35)!;
    canvas
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 1.05),
            radius: 1.05,
            colors: [
              tint.light.withValues(alpha: .55),
              tint.mid.withValues(alpha: .30),
              const Color(0xFF0B1C18),
            ],
            stops: const [0, .30, .85],
          ).createShader(circle),
      )
      ..save()
      ..clipPath(Path()..addOval(circle))
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addOval(circle),
          Path()..addOval(
            Rect.fromCircle(center: centre.translate(0, -2.6), radius: r),
          ),
        ),
        Paint()
          ..shader = LinearGradient(
            colors: [
              light.withValues(alpha: 0),
              light,
              light.withValues(alpha: 0),
            ],
          ).createShader(circle)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.tint != tint || old.dark != dark;
}

/// A 68 px line of a list: something at the start, a name, a note at the end.
class RadioRow extends StatelessWidget {
  const RadioRow({
    required this.title,
    required this.onTap,
    this.leading,
    this.note,
    this.last = false,
    super.key,
  });

  final String title;
  final VoidCallback onTap;
  final Widget? leading;
  final String? note;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return RadioPressable(
      label: note == null ? title : '$title، $note',
      onTap: onTap,
      sink: 0,
      dim: .5,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: look.line)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              const SizedBox(width: 15),
            ],
            Expanded(child: Text(title, style: look.serif(18, height: 1.35))),
            if (note case final note?) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.textScalerOf(context).scale(110),
                ),
                child: RadioText(
                  note,
                  look.sans(13.5, color: look.faint),
                  align: TextAlign.end,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// An icon in a quiet circle, at the start of a [RadioRow].
class RadioRowIcon extends StatelessWidget {
  const RadioRowIcon(this.glyph, {super.key});

  final RadioGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: look.fill),
      child: SizedBox.square(
        dimension: 36,
        child: Center(child: RadioIcon(glyph, color: look.accent, size: 19)),
      ),
    );
  }
}

/// A glossy bead: the emerald on the listening curve, the sapphire on the
/// sleep timer. Drawn, not a picture.
class RadioBead extends StatelessWidget {
  const RadioBead(this.tint, {required this.size, super.key});

  final RadioTint tint;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _BeadPainter(tint, RadioLook.of(context).dark),
  );
}

class _BeadPainter extends CustomPainter {
  const _BeadPainter(this.tint, this.dark);

  final RadioTint tint;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final centre = Offset(r, r);
    final circle = Rect.fromCircle(center: centre, radius: r);
    canvas
      ..drawCircle(
        centre.translate(0, r * .30),
        r * .86,
        Paint()
          ..color = (dark ? tint.light : tint.deep).withValues(
            alpha: dark ? .28 : .34,
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .34),
      )
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, .95),
            radius: 1.15,
            colors: [
              Color.lerp(tint.light, tint.pale, .25)!,
              tint.light,
              tint.mid,
              tint.deep,
            ],
            stops: const [0, .22, .58, 1],
          ).createShader(circle),
      )
      ..save()
      ..translate(r * .70, r * .52)
      ..rotate(-.62)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * .52, height: r * .27),
        Paint()
          ..color = const Color(0xD9FFFFFF)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .045),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BeadPainter old) => old.tint != tint || old.dark != dark;
}

/// A wide pill button.
class RadioPill extends StatelessWidget {
  const RadioPill({
    required this.label,
    required this.onTap,
    this.night = false,
    this.quiet = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;

  /// The sleep timer's blue instead of the radio's green.
  final bool night;

  /// A second choice: no fill colour of its own.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return RadioPressable(
      label: label,
      onTap: onTap,
      sink: .03,
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(29),
          color: quiet ? look.fill : null,
          gradient: quiet
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: night ? look.nightPrimary : look.primary,
                ),
          boxShadow: quiet
              ? null
              : night
              ? look.nightShadow
              : look.primaryShadow,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: look.sans(
            16,
            weight: FontWeight.w700,
            color: quiet
                ? look.text
                : night
                ? look.onNight
                : look.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// The station's name. A new name comes in from the side it was asked for.
class RadioNameSwitcher extends StatefulWidget {
  const RadioNameSwitcher({
    required this.name,
    required this.style,
    required this.direction,
    this.travel = 46,
    this.lines = 1,
    this.alignment = Alignment.center,
    super.key,
  });

  final String name;
  final TextStyle style;

  /// 1 the new name comes from the right, -1 from the left, 0 in place.
  final int direction;
  final double travel;

  /// With 2, a long name is broken before its last word.
  final int lines;
  final AlignmentGeometry alignment;

  @override
  State<RadioNameSwitcher> createState() => _RadioNameSwitcherState();
}

class _RadioNameSwitcherState extends State<RadioNameSwitcher>
    with SingleTickerProviderStateMixin {
  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
    value: 1,
  );
  String? _old;
  int _direction = 0;

  @override
  void didUpdateWidget(RadioNameSwitcher old) {
    super.didUpdateWidget(old);
    if (old.name == widget.name) return;
    _old = old.name;
    _direction = widget.direction;
    _change.forward(from: 0);
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  Widget _name(String name) {
    var shown = name;
    if (widget.lines == 2) {
      final cut = name.lastIndexOf(' ');
      if (cut > 0) shown = name.replaceRange(cut, cut + 1, '\n');
    }
    final right = widget.alignment != Alignment.center;
    return Align(
      alignment: widget.alignment,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: widget.alignment,
        child: Text(
          shown,
          textAlign: right ? TextAlign.start : TextAlign.center,
          style: widget.style,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.name,
    excludeSemantics: true,
    child: AnimatedBuilder(
      animation: _change,
      builder: (context, _) {
        final p = Curves.easeOutQuart.transform(_change.value);
        final gone = (1 - p * 1.8).clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_old case final old? when gone > 0)
              Opacity(
                opacity: gone,
                child: Transform.translate(
                  offset: Offset(-_direction * widget.travel * p, 0),
                  child: _name(old),
                ),
              ),
            Opacity(
              opacity: ((p - .2) * 1.4).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(_direction * widget.travel * (1 - p), 0),
                child: _name(widget.name),
              ),
            ),
          ],
        );
      },
    ),
  );
}
