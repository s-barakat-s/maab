import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../domain/bead_style.dart';
import '../../domain/misbaha_geometry.dart';
import '../controllers/tasbeeh_controller.dart';
import '../painters/misbaha_assets.dart';
import '../painters/misbaha_painter.dart';
import '../widgets/bead_style_sheet.dart';
import '../widgets/dhikr_wheel.dart';
import '../widgets/tasbeeh_icons.dart';
import '../widgets/tasbeeh_theme.dart';

/// The whole misbaha experience on one route: counting, "شكل السبحة" and the
/// "تقبّل الله منك" completion. Persisting values is left to the callbacks.
class TasbeehScreen extends StatefulWidget {
  const TasbeehScreen({
    super.key,
    this.adhkar = defaultAdhkar,
    this.initialDhikr = 0,
    this.initialCount = 0,
    this.initialTarget = 33,
    this.initialStyle = BeadStyle.emerald,
    this.initialVibration = true,
    required this.dark,
    this.onBack,
    this.onOpenStats,
    this.onCount,
    this.onCompleted,
    this.onDhikrChanged,
    this.onStyleSaved,
    this.onVibrationChanged,
  });

  static const List<String> defaultAdhkar = [
    'سبحان الله',
    'لا إله إلا الله',
    'سبحان الله وبحمده',
    'الحمد لله',
    'الله أكبر',
    'أستغفر الله',
  ];

  final List<String> adhkar;
  final int initialDhikr;
  final int initialCount;
  final int initialTarget;
  final BeadStyle initialStyle;
  final bool initialVibration;

  /// Usually `Theme.of(context).brightness == Brightness.dark`.
  final bool dark;

  final VoidCallback? onBack;
  final VoidCallback? onOpenStats;

  /// After every bead, reset included.
  final void Function(String dhikr, int count)? onCount;

  /// Once per finished round.
  final void Function(String dhikr, int target)? onCompleted;
  final ValueChanged<int>? onDhikrChanged;
  final void Function(BeadStyle style, int target)? onStyleSaved;
  final ValueChanged<bool>? onVibrationChanged;

  @override
  State<TasbeehScreen> createState() => TasbeehScreenState();
}

class TasbeehScreenState extends State<TasbeehScreen>
    with SingleTickerProviderStateMixin {
  late int _dhikr = widget.initialDhikr;
  late int _draftTarget = widget.initialTarget;
  MisbahaAssets? _assets;

  late final TasbeehController controller = TasbeehController(
    vsync: this,
    count: widget.initialCount,
    target: widget.initialTarget,
    style: widget.initialStyle,
    vibration: widget.initialVibration,
    onCountChanged: (n) => widget.onCount?.call(widget.adhkar[_dhikr], n),
    onCompleted: () => widget.onCompleted?.call(widget.adhkar[_dhikr], controller.target),
  );

  @override
  void initState() {
    super.initState();
    MisbahaAssets.load().then((a) {
      if (mounted) setState(() => _assets = a);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller.reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _back() {
    if (controller.customizing) {
      controller.closeStyles(save: false);
    } else if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  void _pickDhikr(int i) {
    if (i == _dhikr) return;
    setState(() => _dhikr = i);
    controller.reset();
    widget.onDhikrChanged?.call(i);
  }

  void _nextDhikr() => controller.startAgain(
    whenHidden: () {
      final i = (_dhikr + 1) % widget.adhkar.length;
      setState(() => _dhikr = i);
      widget.onDhikrChanged?.call(i);
    },
  );

  void _openStyles() {
    setState(() => _draftTarget = controller.target);
    controller.openStyles();
  }

  void _saveStyle() {
    controller.closeStyles(save: true, target: _draftTarget);
    widget.onStyleSaved?.call(controller.style, _draftTarget);
  }

  void _toggleVibration() {
    setState(() => controller.vibration = !controller.vibration);
    widget.onVibrationChanged?.call(controller.vibration);
  }

  @override
  Widget build(BuildContext context) {
    final theme = TasbeehTheme.of(dark: widget.dark);
    final safe = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: controller,
      // System back closes the bead sheet first, then leaves the page as usual.
      builder: (context, child) => PopScope(
        canPop: !controller.customizing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.closeStyles(save: false);
        },
        child: child!,
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle(
          style: theme.sans(15),
          child: LayoutBuilder(
            builder: (context, box) {
              // Design space: at least 390 x 800, scaled uniformly to the device.
              final k = math.min(box.maxWidth / 390, box.maxHeight / 800);
              final stage = Size(box.maxWidth / k, box.maxHeight / k);
              return MediaQuery.withNoTextScaling(
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox.fromSize(
                    size: stage,
                    child: AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) =>
                          _stage(theme, stage, safe.top / k, safe.bottom / k),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _stage(TasbeehTheme theme, Size size, double safeTop, double safeBottom) {
    final c = controller;
    final t = c.revealTime;
    final done = t != null;
    final zoom = t == null ? 0.0 : RevealTimeline.zoom(t);
    final sheet = c.sheet;
    final show = c.stageOpacity;

    // Extra height on tall phones is shared above and below the middle.
    final shift = (size.height - 844) / 2;
    final dx = (size.width - 390) / 2;
    final sheetHeight = BeadStyleSheet.height + math.max(0, safeBottom - 34);

    final counting = (t == null ? 1.0 : RevealTimeline.uiOpacity(t)) * (1 - sheet) * show;
    final number =
        (t == null ? 1.0 : RevealTimeline.numberOpacity(t)) * (1 - sheet) * show;
    final message = t == null ? 0.0 : RevealTimeline.message(t) * show;
    final buttons = t == null ? 0.0 : RevealTimeline.buttons(t) * show;

    // The arc rises above the sheet while choosing beads.
    final arcY = Misbaha.lerp(
      Misbaha.arcCenterY + shift,
      size.height - sheetHeight + 88,
      sheet,
    );
    final fullY = Misbaha.fullCenterY + shift;

    final frame = Misbaha.solve(
      count: c.target,
      progress: c.progress,
      zoom: zoom,
      hang: c.hang,
      reveal: t == null ? 0 : RevealTimeline.lowerHalf(t),
      arcCenterY: arcY,
      fullCenterY: fullY,
    );

    final assets = _assets;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => c.tap(d.localPosition),
      onHorizontalDragStart: (_) => c.dragStart(),
      onHorizontalDragUpdate: (d) => c.dragUpdate(d.delta.dx),
      onHorizontalDragEnd: (d) => c.dragEnd(fling: (d.primaryVelocity ?? 0) < -250),
      child: Semantics(
        label: '${widget.adhkar[_dhikr]}، ${c.count} من ${c.target}',
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BackgroundPainter(
                  theme: theme,
                  from: c.previousStyle,
                  to: c.style,
                  blend: c.styleBlend,
                  center: Misbaha.lerp(
                    Misbaha.lerp(560 + shift, fullY - 8, zoom),
                    arcY - 122,
                    sheet,
                  ),
                ),
              ),
            ),
            if (assets != null)
              Positioned.fill(
                child: Opacity(
                  opacity: show,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: MisbahaPainter(
                        frame: frame,
                        assets: assets,
                        dark: theme.dark,
                        style: c.style,
                        previousStyle: c.previousStyle,
                        styleBlend: c.styleBlend,
                        sweep: t == null ? null : RevealTimeline.sweep(t),
                        sweepStrength: t == null ? 0 : RevealTimeline.sweepStrength(t),
                        dx: dx,
                      ),
                    ),
                  ),
                ),
              ),
            if (c.ripple case final double p?)
              Positioned(
                left: (c.rippleAt ?? Offset(size.width / 2, 612 + shift)).dx - 35,
                top: (c.rippleAt ?? Offset(size.width / 2, 612 + shift)).dy - 35,
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: .5 + 1.1 * p,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.text.withAlpha((.16 * (1 - p) * 255).round()),
                      ),
                    ),
                  ),
                ),
              ),

            // --- counting -----------------------------------------------------
            _Fade(
              opacity: counting,
              top:
                  112 +
                  shift * .6 -
                  18 * (t == null ? 0 : 1 - RevealTimeline.uiOpacity(t)),
              child: DhikrWheel(
                items: widget.adhkar,
                index: _dhikr,
                onChanged: _pickDhikr,
                theme: theme,
              ),
            ),
            _Fade(
              opacity: number,
              top: 478 + shift,
              passThrough: true,
              child: Column(
                children: [
                  Transform.translate(
                    offset: const Offset(0, 10), // Outfit sits high in its line box
                    child: Transform.scale(
                      scale: c.numberScale,
                      child: Text('${c.count}', style: theme.number(124, spacing: -5)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'من '),
                        TextSpan(
                          text: '${c.target}',
                          style: theme.number(15.5, color: theme.textSoft),
                        ),
                      ],
                    ),
                    style: theme.sans(15.5, color: theme.textSoft),
                  ),
                ],
              ),
            ),
            _Fade(
              opacity: counting,
              top: 668 + shift,
              passThrough: true,
              child: Text(
                'انقر في أي مكان، أو اسحب الحبة',
                textAlign: TextAlign.center,
                style: theme.sans(13.5, color: theme.textFaint),
              ),
            ),
            _Fade(
              opacity: counting,
              bottom:
                  math.max(42, safeBottom + 8) -
                  18 * (t == null ? 0 : 1 - RevealTimeline.uiOpacity(t)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _RoundButton(
                      theme,
                      TasbeehGlyph.reset,
                      'ابدأ من الأول',
                      c.reset,
                      size: 54,
                    ),
                    _StyleButton(theme, c.style, _openStyles),
                    _RoundButton(
                      theme,
                      TasbeehGlyph.vibration,
                      'الاهتزاز',
                      _toggleVibration,
                      size: 54,
                      active: c.vibration,
                    ),
                  ],
                ),
              ),
            ),

            // --- completion ------------------------------------------------------
            _Fade(
              opacity: message,
              top: fullY - 74 + 14 * (1 - message),
              passThrough: true,
              child: Column(
                children: [
                  Text('تقبّل الله منك', style: theme.serif(34)),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${c.target}',
                          style: theme.number(15.5, color: theme.textSoft),
                        ),
                        const TextSpan(text: ' مرة'),
                      ],
                    ),
                    style: theme.sans(15.5, color: theme.textSoft, height: 1.7),
                  ),
                  Text(
                    widget.adhkar[_dhikr],
                    style: theme.sans(15.5, color: theme.textSoft, height: 1.5),
                  ),
                ],
              ),
            ),
            _Fade(
              opacity: buttons,
              bottom: math.max(42, safeBottom + 8) - 20 * (1 - buttons),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    TasbeehButton(theme: theme, label: 'الذكر التالي', onTap: _nextDhikr),
                    const SizedBox(height: 4),
                    Semantics(
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: c.startAgain,
                        child: SizedBox(
                          height: 46,
                          child: Center(
                            child: Text(
                              'مرة أخرى',
                              style: theme.sans(15, bold: true, color: theme.textSoft),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // --- top bar -----------------------------------------------------------
            Positioned(
              top: math.max(52, safeTop + 6),
              left: 18,
              right: 18,
              child: SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: sheet,
                      child: Text('شكل السبحة', style: theme.serif(20)),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _RoundButton(
                          theme,
                          TasbeehGlyph.back,
                          'رجوع',
                          _back,
                          stroke: 2,
                          icon: 19,
                        ),
                        Opacity(
                          opacity: 1 - sheet,
                          child: IgnorePointer(
                            ignoring: sheet > .5,
                            child: _RoundButton(
                              theme,
                              TasbeehGlyph.chart,
                              'الإحصائيات',
                              widget.onOpenStats ?? () {},
                              icon: 19,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // --- sheet ---------------------------------------------------------------
            if (sheet > 0 && !done)
              Positioned(
                left: 0,
                right: 0,
                bottom: -(sheetHeight + 40) * (1 - sheet),
                height: sheetHeight,
                child: GestureDetector(
                  onTap: () {}, // taps on the sheet never count
                  child: BeadStyleSheet(
                    theme: theme,
                    style: c.style,
                    target: _draftTarget,
                    onStyle: c.previewStyle,
                    onTarget: (n) => setState(() => _draftTarget = n),
                    onSave: _saveStyle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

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
          child: TasbeehIcon(glyph, color: theme.text, size: icon, stroke: stroke),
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
    Color ambient(BeadStyle s) => Color(theme.dark ? s.ambientDark : s.ambientLight);
    double strength(BeadStyle s) =>
        theme.dark ? s.ambientDarkOpacity : s.ambientLightOpacity;
    final color = Color.lerp(ambient(from), ambient(to), blend)!;
    final alpha = Misbaha.lerp(strength(from), strength(to), blend) * 255;
    final spot = Rect.fromCircle(center: Offset(size.width / 2, center), radius: 330);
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
