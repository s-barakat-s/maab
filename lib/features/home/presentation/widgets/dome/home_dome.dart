import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// Sizes of the top of the page, measured on the 390 wide design.
@immutable
class HomeDomeMetrics {
  const HomeDomeMetrics({required this.scale, required this.topInset});

  factory HomeDomeMetrics.of(BuildContext context) {
    final media = MediaQuery.of(context);
    return HomeDomeMetrics(
      scale: (media.size.width / 390).clamp(.82, 1.25),
      topInset: media.padding.top,
    );
  }

  final double scale;
  final double topInset;

  /// Where the page sheet starts over the dome.
  double get sheetTop => topInset + 314 * scale;

  double get height => domeTop + HomeStyle.domeHeight * scale;
  double get domeTop => topInset;
  double get nameTop => domeTop + 174 * scale;

  /// The tip of the dome, where the light behind it is centred.
  double get tip => domeTop + 106 * scale;

  /// How far below their place the dome and the sheet start the opening. They
  /// rise together, so the foot of the dome is never seen above the sheet.
  double get rise => 38 * scale;
}

/// The sky, the dome and the prayer written on it.
///
/// [entrance] runs once from 0 to 1: the sky lights up, the dome rises out of
/// it, the light reaches the dome, then the words appear.
class HomeDome extends StatelessWidget {
  const HomeDome({
    required this.metrics,
    required this.entrance,
    required this.wordsOpacity,
    required this.prayerName,
    this.remainingLabel,
    super.key,
  });

  final HomeDomeMetrics metrics;
  final Animation<double> entrance;

  /// The words clear before the sheet reaches them.
  final Animation<double> wordsOpacity;
  final String prayerName;

  /// Time left for the next prayer; the line is left out while it is unknown.
  final String? remainingLabel;

  /// The rise shared by the dome and the sheet, from [HomeDomeMetrics.rise]
  /// below their place to 0.
  static Animation<double> riseOf(
    Animation<double> entrance,
    HomeDomeMetrics metrics,
  ) => Tween<double>(begin: metrics.rise, end: 0)
      .chain(
        CurveTween(curve: const Interval(.04, .58, curve: Curves.easeOutQuart)),
      )
      .animate(entrance);

  Animation<double> _part(double from, double to, [Curve? curve]) => CurveTween(
    curve: Interval(from, to, curve: curve ?? Curves.easeOutCubic),
  ).animate(entrance);

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final scale = metrics.scale;
    final words = _part(.5, .84);

    Widget dome(String asset) => Image.asset(
      asset,
      width: style.domeWidth * scale,
      height: HomeStyle.domeHeight * scale,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );

    return SizedBox(
      height: metrics.height,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          // The sky goes on under the sheet while it is still rising.
          Positioned(
            top: metrics.height - 1,
            left: 0,
            right: 0,
            height: metrics.rise + 1,
            child: ColoredBox(color: style.sky.last),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: style.sky,
              ),
            ),
          ),
          FadeTransition(
            opacity: _part(0, .5, Curves.easeOut),
            child: CustomPaint(
              painter: _SkyGlowPainter(
                colors: style.skyGlow,
                center: metrics.tip,
                radius: (style.dark ? 270 : 215) * scale,
              ),
            ),
          ),
          Positioned.fill(
            top: metrics.domeTop,
            child: HomeRise(
              offset: riseOf(entrance, metrics),
              child: FadeTransition(
                opacity: _part(.04, .3, Curves.easeOut),
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  // Free to be narrower than a tablet, so it stays centred.
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: Stack(
                    children: [
                      dome(style.domeUnlit),
                      FadeTransition(
                        opacity: _part(.26, .92, Curves.easeInOutSine),
                        child: dome(style.dome),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Calms the ribs behind the words so they read at a glance.
          Positioned(
            top: metrics.nameTop - 14 * scale,
            left: 0,
            right: 0,
            height: 160 * scale,
            child: Center(
              child: SizedBox(
                width: 390 * scale,
                height: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 1,
                      transform: const _Flatten(.5),
                      colors: style.dark
                          ? const [Color(0x66030F0B), Color(0x00030F0B)]
                          : const [Color(0xA8063A2A), Color(0x00063A2A)],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: metrics.nameTop,
            left: 24,
            right: 24,
            child: FadeTransition(
              opacity: words,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, .12),
                  end: Offset.zero,
                ).animate(words),
                child: FadeTransition(
                  opacity: wordsOpacity,
                  child: _PrayerWords(
                    name: prayerName,
                    remaining: remainingLabel,
                    scale: scale,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Moves [child] down by [offset], without laying it out again.
class HomeRise extends StatelessWidget {
  const HomeRise({required this.offset, required this.child, super.key});

  final Animation<double> offset;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: offset,
    builder: (context, child) =>
        Transform.translate(offset: Offset(0, offset.value), child: child),
    child: child,
  );
}

class _PrayerWords extends StatelessWidget {
  const _PrayerWords({
    required this.name,
    required this.remaining,
    required this.scale,
  });

  final String name;
  final String? remaining;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.12,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 520),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: Column(
          key: ValueKey(name),
          children: [
            Text(
              name,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: style
                  .title(62 * scale, color: HomeStyle.onDome)
                  .copyWith(height: 1.2),
            ),
            if (remaining case final label?)
              Padding(
                padding: EdgeInsets.only(top: 5 * scale),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: style.sans(17 * scale, color: HomeStyle.onDome),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SkyGlowPainter extends CustomPainter {
  const _SkyGlowPainter({
    required this.colors,
    required this.center,
    required this.radius,
  });

  final List<Color> colors;
  final double center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Rect.fromCircle(
      center: Offset(size.width / 2, center),
      radius: radius,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: colors,
          stops: const [0, .46, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_SkyGlowPainter old) =>
      old.colors != colors || old.center != center || old.radius != radius;
}

/// Turns a round gradient into a wide, low one.
class _Flatten extends GradientTransform {
  const _Flatten(this.ratio);

  /// Half of the painted width that the gradient reaches, 0 to 1.
  final double ratio;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final center = bounds.center;
    final wide = bounds.width * ratio * .84 / bounds.shortestSide;
    return Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(wide, .5, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
  }
}
