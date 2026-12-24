import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_asset_patch.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';

/// Asset-driven upper hardware assembly.
///
/// Portrait uses the single approved-reference fascia, including its chrome
/// shoulder and lower LCD transition. Dedicated landscape switches to the
/// distinct full-width grille. Branding and both hardware actions remain real
/// Flutter controls layered over blank decorative assets.
class RadioSpeakerGrille extends StatelessWidget {
  const RadioSpeakerGrille({
    required this.tokens,
    this.onSleepTimer,
    this.onExit,
    this.sleepTimerActive = false,
    this.compact = false,
    this.scale = 1,
    this.showFascia = true,
    super.key,
  });

  final RadioVisualTokens tokens;
  final VoidCallback? onSleepTimer;
  final VoidCallback? onExit;
  final bool sleepTimerActive;
  final bool compact;
  final double scale;
  final bool showFascia;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final landscape = onExit != null;
      final visibleButton = landscape
          ? (height * .70).clamp(36.0, 76.0).toDouble()
          : (width * .13).clamp(38.0, 62.0).toDouble();
      final touchExtent = math.max(48.0, visibleButton + 6);
      final plaqueWidth = landscape
          ? (width * .15).clamp(88.0, 190.0).toDouble()
          : (width * .245).clamp(84.0, 146.0).toDouble();
      final plaqueHeight = plaqueWidth * 81 / 183;
      return RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            if (showFascia)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: landscape
                        ? _WarmFascia(
                            landscape: true,
                            child: RadioAssetPatch(
                              asset: RadioMaterialAssets.v4LandscapeFascia,
                              centerSlice: const Rect.fromLTRB(
                                60,
                                0,
                                1132,
                                171,
                              ),
                              fallback: _FasciaFallback(tokens: tokens),
                            ),
                          )
                        : _WarmFascia(
                            landscape: false,
                            child: Image.asset(
                              RadioMaterialAssets.v4UpperFascia,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) =>
                                  _FasciaFallback(tokens: tokens),
                            ),
                          ),
                  ),
                ),
              ),
            if (showFascia)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      painter: _GrilleLightingPainter(landscape: landscape),
                    ),
                  ),
                ),
              ),
            Center(
              child: _BrandPlaque(
                tokens: tokens,
                width: plaqueWidth,
                height: plaqueHeight,
              ),
            ),
            if (onExit != null)
              Positioned(
                left: compact ? 2 : 5,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _HardwareButton(
                    tokens: tokens,
                    icon: Icons.close_fullscreen_rounded,
                    label: 'الخروج من وضع الراديو',
                    active: false,
                    visibleSize: visibleButton,
                    touchExtent: touchExtent,
                    onTap: onExit!,
                  ),
                ),
              ),
            if (onSleepTimer != null)
              Positioned(
                right: compact ? 2 : 5,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _HardwareButton(
                    tokens: tokens,
                    icon: Icons.bedtime_rounded,
                    label: sleepTimerActive
                        ? 'مؤقت النوم نشط'
                        : 'فتح مؤقت النوم',
                    active: sleepTimerActive,
                    showStar: !landscape,
                    visibleSize: visibleButton,
                    touchExtent: touchExtent,
                    onTap: onSleepTimer!,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _WarmFascia extends StatelessWidget {
  const _WarmFascia({required this.landscape, required this.child});

  final bool landscape;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: ColorFilter.matrix(
      landscape
          ? const <double>[
              1.04,
              0,
              0,
              0,
              3,
              0,
              1.015,
              0,
              0,
              1,
              0,
              0,
              .92,
              0,
              0,
              0,
              0,
              0,
              1,
              0,
            ]
          : const <double>[
              1.08,
              0,
              0,
              0,
              5,
              0,
              1.025,
              0,
              0,
              2,
              0,
              0,
              .86,
              0,
              0,
              0,
              0,
              0,
              1,
              0,
            ],
    ),
    child: child,
  );
}

class _GrilleLightingPainter extends CustomPainter {
  const _GrilleLightingPainter({required this.landscape});

  final bool landscape;

  @override
  void paint(Canvas canvas, Size size) {
    final panel = landscape
        ? Rect.fromLTWH(
            size.width * .018,
            size.height * .07,
            size.width * .964,
            size.height * .83,
          )
        : Rect.fromLTWH(
            size.width * .026,
            size.height * .08,
            size.width * .948,
            size.height * .72,
          );
    final panelRadius = Radius.circular(math.min(18, panel.height * .18));
    final shape = RRect.fromRectAndRadius(panel, panelRadius);
    canvas.save();
    canvas.clipRRect(shape);

    canvas.drawRect(
      panel,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: const Alignment(.45, .25),
          colors: [
            Colors.white.withValues(alpha: .13),
            const Color(0xFFFFE2A0).withValues(alpha: .055),
            Colors.transparent,
          ],
          stops: const [0, .34, .72],
        ).createShader(panel),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        panel.left,
        panel.bottom - panel.height * .14,
        panel.width,
        panel.height * .14,
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: .14)],
        ).createShader(panel),
    );
    canvas.restore();

    canvas.drawRRect(
      shape.deflate(.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0xFFFFE9B7).withValues(alpha: .36),
    );
  }

  @override
  bool shouldRepaint(covariant _GrilleLightingPainter oldDelegate) =>
      oldDelegate.landscape != landscape;
}

class _FasciaFallback extends StatelessWidget {
  const _FasciaFallback({required this.tokens});

  final RadioVisualTokens tokens;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          tokens.grilleChampagneLight,
          tokens.grilleChampagneMid,
          tokens.grilleChampagneDark,
        ],
      ),
      border: Border.all(color: tokens.metalTrim, width: 1.2),
    ),
  );
}

class _BrandPlaque extends StatelessWidget {
  const _BrandPlaque({
    required this.tokens,
    required this.width,
    required this.height,
  });

  final RadioVisualTokens tokens;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height * .42),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .38),
                    blurRadius: height * .09,
                    spreadRadius: -1,
                    offset: Offset(0, height * .075),
                  ),
                ],
              ),
            ),
            Image.asset(
              RadioMaterialAssets.v4BrandPlaque,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
            ),
            Positioned(
              left: width * .14,
              right: width * .14,
              top: height * .13,
              height: height * .18,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: .34),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: width * .12,
              right: width * .12,
              bottom: height * .075,
              height: 1,
              child: ColoredBox(
                color: tokens.brassBezelDark.withValues(alpha: .58),
              ),
            ),
            Center(
              child: Text(
                'مَآب',
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  color: tokens.cabinetBottom,
                  fontSize: height * .53,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: .20),
                      offset: const Offset(0, -.55),
                    ),
                    Shadow(
                      color: Colors.white.withValues(alpha: .40),
                      offset: const Offset(0, .75),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HardwareButton extends StatefulWidget {
  const _HardwareButton({
    required this.tokens,
    required this.icon,
    required this.label,
    required this.active,
    required this.visibleSize,
    required this.touchExtent,
    required this.onTap,
    this.showStar = false,
  });

  final RadioVisualTokens tokens;
  final IconData icon;
  final String label;
  final bool active;
  final bool showStar;
  final double visibleSize;
  final double touchExtent;
  final VoidCallback onTap;

  @override
  State<_HardwareButton> createState() => _HardwareButtonState();
}

class _HardwareButtonState extends State<_HardwareButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: widget.active,
    label: widget.label,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: SizedBox.square(
        dimension: widget.touchExtent,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            transform: Matrix4.translationValues(0, _pressed ? 1.5 : 0, 0),
            width: widget.visibleSize,
            height: widget.visibleSize,
            child: Stack(
              fit: StackFit.expand,
              alignment: Alignment.center,
              children: [
                Image.asset(
                  RadioMaterialAssets.v4TimerButton,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
                Center(
                  child: Icon(
                    widget.icon,
                    color: Color.lerp(
                      widget.tokens.cabinetBottom,
                      widget.tokens.woodFrameDark,
                      .25,
                    ),
                    size: widget.visibleSize * .43,
                  ),
                ),
                if (widget.showStar)
                  Positioned(
                    right: widget.visibleSize * .19,
                    top: widget.visibleSize * .22,
                    child: Icon(
                      Icons.star_rounded,
                      size: widget.visibleSize * .15,
                      color: widget.tokens.woodFrameDark,
                    ),
                  ),
                if (widget.active)
                  Positioned(
                    bottom: widget.visibleSize * .10,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.tokens.liveDot,
                        boxShadow: [
                          BoxShadow(
                            color: widget.tokens.liveDot.withValues(alpha: .5),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
