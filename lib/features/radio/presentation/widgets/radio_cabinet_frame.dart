import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_asset_patch.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';

/// The complete manufactured enclosure: a deep walnut shell, a shadowed
/// separation channel, a polished inner metal frame, a fine brass transition,
/// then the recessed green leather control deck.
///
/// This widget is intentionally static and isolated from the controls. Rotary
/// updates and timer ticks therefore repaint their own boundaries rather than
/// the cabinet textures and bevels.
class RadioCabinetFrame extends StatelessWidget {
  const RadioCabinetFrame({
    required this.tokens,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.borderRadius = 30,
    this.woodThickness = 12,
    this.topWoodThickness,
    this.portraitShell = false,
    super.key,
  });

  final RadioVisualTokens tokens;
  final Widget child;
  final EdgeInsets padding;
  final double borderRadius;

  /// Visible wood at the side and lower faces. [topWoodThickness] may be
  /// larger in portrait so the handle bases have a believable top surface.
  final double woodThickness;
  final double? topWoodThickness;
  final bool portraitShell;

  @override
  Widget build(BuildContext context) {
    if (portraitShell) {
      return _V4PortraitCabinetFrame(
        tokens: tokens,
        padding: padding,
        borderRadius: borderRadius,
        child: child,
      );
    }
    final topDepth = topWoodThickness ?? woodThickness + 4;
    final outerRadius = BorderRadius.circular(borderRadius);
    final innerRadius = (borderRadius - woodThickness * .42).clamp(14.0, 32.0);
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: outerRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .42),
              blurRadius: 2,
              offset: const Offset(0, 3),
            ),
            BoxShadow(
              color: tokens.enclosureShadow.withValues(alpha: .38),
              blurRadius: 18,
              spreadRadius: -3,
              offset: const Offset(0, 11),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: outerRadius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: tokens.woodFrame),
                    Image.asset(
                      RadioMaterialAssets.walnutGrain,
                      scale: 2,
                      repeat: ImageRepeat.repeat,
                      alignment: Alignment.topLeft,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => const SizedBox.expand(),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFFD28A49).withValues(alpha: .28),
                            const Color(0xFF9A5529).withValues(alpha: .12),
                            const Color(0xFF4B230F).withValues(alpha: .42),
                            Colors.black.withValues(alpha: .54),
                          ],
                          stops: const [0, .25, .72, 1],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.topCenter,
                      child: FractionallySizedBox(
                        widthFactor: .91,
                        child: Container(
                          height: topDepth * .46,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(borderRadius),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: .22),
                                tokens.woodHighlight.withValues(alpha: .18),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _WalnutCabinetPainter(tokens, borderRadius),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                woodThickness,
                topDepth,
                woodThickness,
                woodThickness,
              ),
              child: _InnerHardwareFrame(
                tokens: tokens,
                radius: innerRadius,
                padding: padding,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V4PortraitCabinetFrame extends StatelessWidget {
  const _V4PortraitCabinetFrame({
    required this.tokens,
    required this.padding,
    required this.borderRadius,
    required this.child,
  });

  final RadioVisualTokens tokens;
  final EdgeInsets padding;
  final double borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final side = (width * .034).clamp(10.0, 22.0).toDouble();
      final top = (width * .078).clamp(24.0, 48.0).toDouble();
      final bottom = (width * .026).clamp(8.0, 18.0).toDouble();
      final radius = BorderRadius.circular(borderRadius);
      return RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: radius),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(side, top, side, bottom),
                child: RadioMaterialSurface(
                  padding: padding,
                  borderRadius: BorderRadius.circular(borderRadius - 8),
                  baseGradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF285B32),
                      Color(0xFF1A4323),
                      Color(0xFF12331A),
                    ],
                    stops: [0, .54, 1],
                  ),
                  textureAsset: RadioMaterialAssets.greenLeather,
                  textureOpacity: .46,
                  highlightAlpha: .085,
                  shadeAlpha: .10,
                  border: Border.all(color: tokens.brassHighlight, width: 1.15),
                  child: RepaintBoundary(child: child),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: RadioAssetPatch(
                      asset: RadioMaterialAssets.v4PortraitWoodShell,
                      centerSlice: const Rect.fromLTRB(110, 118, 544, 680),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _InnerHardwareFrame extends StatelessWidget {
  const _InnerHardwareFrame({
    required this.tokens,
    required this.radius,
    required this.padding,
    required this.child,
  });

  final RadioVisualTokens tokens;
  final double radius;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2.2),
    decoration: BoxDecoration(
      color: const Color(0xFF26150C),
      borderRadius: BorderRadius.circular(radius + 3),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .72),
          blurRadius: 5,
          offset: const Offset(0, 2.5),
          blurStyle: BlurStyle.inner,
        ),
      ],
    ),
    child: Container(
      padding: const EdgeInsets.all(3.4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0xFFFFF7DA),
            Color(0xFFD8D1B8),
            Color(0xFF9D9886),
            Color(0xFFF0DCA7),
            Color(0xFF746C5A),
          ],
          stops: const [0, .27, .53, .72, 1],
        ),
        borderRadius: BorderRadius.circular(radius + 1),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: .42),
            blurRadius: 1.5,
            offset: const Offset(0, 1),
            blurStyle: BlurStyle.inner,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: .38),
            blurRadius: 4,
            offset: const Offset(0, -2),
            blurStyle: BlurStyle.inner,
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(1.8),
        decoration: BoxDecoration(
          color: const Color(0xFF1B201B),
          borderRadius: BorderRadius.circular(radius - 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .65),
              blurRadius: 4,
              offset: const Offset(0, 2),
              blurStyle: BlurStyle.inner,
            ),
          ],
        ),
        child: RadioMaterialSurface(
          padding: padding,
          borderRadius: BorderRadius.circular(radius - 3.5),
          baseGradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF285B32), Color(0xFF1A4323), Color(0xFF12331A)],
            stops: [0, .54, 1],
          ),
          textureAsset: RadioMaterialAssets.greenLeather,
          textureOpacity: .46,
          highlightAlpha: .085,
          shadeAlpha: .11,
          border: Border.all(color: tokens.brassHighlight, width: 1.15),
          // Dynamic controls terminate their repaint propagation here; the
          // walnut, metal extrusion and leather texture remain cached.
          child: RepaintBoundary(child: child),
        ),
      ),
    ),
  );
}

class _WalnutCabinetPainter extends CustomPainter {
  const _WalnutCabinetPainter(this.tokens, this.radius);

  final RadioVisualTokens tokens;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shell = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    canvas.drawRRect(
      shell.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xFF2B140A),
    );
    canvas.drawRRect(
      shell.deflate(3.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFE2A064),
            tokens.woodHighlight.withValues(alpha: .48),
            tokens.woodFrameDark.withValues(alpha: .82),
          ],
        ).createShader(rect),
    );
    final lower = Path()
      ..moveTo(radius * .55, size.height - 3.2)
      ..lineTo(size.width - radius * .55, size.height - 3.2);
    canvas.drawPath(
      lower,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: .38),
    );
  }

  @override
  bool shouldRepaint(covariant _WalnutCabinetPainter oldDelegate) =>
      oldDelegate.tokens != tokens || oldDelegate.radius != radius;
}
