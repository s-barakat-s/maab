part of '../screens/tasbeeh_home_screen.dart';

/// Full-width positioned block that stops taking touches once it has faded.
class _Fade extends StatelessWidget {
  const _Fade({
    required this.opacity,
    required this.child,
    this.top,
    this.bottom,
    this.passThrough = false,
  });

  final double opacity;
  final double? top;
  final double? bottom;
  final bool passThrough;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: top,
    bottom: bottom,
    child: IgnorePointer(
      ignoring: passThrough || opacity < .5,
      child: ExcludeSemantics(
        excluding: opacity < .5,
        child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
      ),
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(
    this.theme,
    this.glyph,
    this.label,
    this.onTap, {
    this.size = 44,
    this.icon = 21,
    this.stroke = 1.8,
    this.active = true,
  });

  final TasbeehTheme theme;
  final TasbeehGlyph glyph;
  final String label;
  final VoidCallback onTap;
  final double size;
  final double icon;
  final double stroke;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: theme.fill),
          child: Opacity(
            opacity: active ? 1 : .4,
            child: TasbeehIcon(
              glyph,
              color: theme.text,
              size: icon,
              stroke: stroke,
            ),
          ),
        ),
      ),
    ),
  );
}

class _StyleButton extends StatelessWidget {
  const _StyleButton(this.theme, this.style, this.onTap);

  final TasbeehTheme theme;
  final BeadStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      key: const ValueKey('tasbeeh-appearance'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsetsDirectional.only(start: 9, end: 22),
        decoration: BoxDecoration(
          color: theme.fill,
          borderRadius: BorderRadius.circular(27),
        ),
        child: Row(
          children: [
            Image.asset(
              style.beadAsset,
              width: 36,
              height: 36,
              filterQuality: FilterQuality.medium,
            ),
            const SizedBox(width: 10),
            Text('شكل السبحة', style: theme.sans(15, bold: true)),
          ],
        ),
      ),
    ),
  );
}

/// Page gradient plus the large soft light, tinted by the chosen bead.
class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter({
    required this.theme,
    required this.from,
    required this.to,
    required this.blend,
    required this.center,
  });

  final TasbeehTheme theme;
  final BeadStyle from;
  final BeadStyle to;
  final double blend;
  final double center;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: theme.background,
          stops: theme.backgroundStops,
        ).createShader(rect),
    );
    Color ambient(BeadStyle s) =>
        Color(theme.dark ? s.ambientDark : s.ambientLight);
    double strength(BeadStyle s) =>
        theme.dark ? s.ambientDarkOpacity : s.ambientLightOpacity;
    final color = Color.lerp(ambient(from), ambient(to), blend)!;
    final alpha = Misbaha.lerp(strength(from), strength(to), blend) * 255;
    final spot = Rect.fromCircle(
      center: Offset(size.width / 2, center),
      radius: 330,
    );
    canvas.drawRect(
      spot,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withAlpha(alpha.round()),
            color.withAlpha((alpha * .3).round()),
            color.withAlpha(0),
          ],
          stops: const [0, .58, 1],
        ).createShader(spot),
    );
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) =>
      old.theme != theme ||
      old.from != from ||
      old.to != to ||
      old.blend != blend ||
      old.center != center;
}
