import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../tasbeeh/domain/bead_style.dart';
import '../../../tasbeeh/domain/misbaha_geometry.dart';
import '../../../tasbeeh/presentation/painters/misbaha_assets.dart';
import '../../../tasbeeh/presentation/widgets/bead_style_sheet.dart';
import '../../../tasbeeh/presentation/widgets/tasbeeh_icons.dart';
import '../../../tasbeeh/presentation/widgets/tasbeeh_theme.dart';
import '../../domain/strand_motion.dart';
import '../../domain/wird.dart';
import '../controllers/wird_controller.dart';
import '../../data/mushaf_fonts.dart';
import '../painters/strand_painter.dart';
import '../widgets/bead_picker_sheet.dart';
import '../widgets/dhikr_text.dart';

/// Reads one wird, dhikr by dhikr, with its beads.
class WirdScreen extends StatefulWidget {
  const WirdScreen({
    super.key,
    required this.wird,
    required this.dark,
    this.initialStep = 0,
    this.initialCount = 0,
    this.style = BeadStyle.emerald,
    this.vibration = true,
    this.onBack,
    this.onProgress,
    this.onFinished,
    this.onDone,
    this.onStyleSaved,
    this.onController,
    this.countForStep,
    this.onRestart,
    this.onOptions,
    this.onDetails,
    this.initialCompleted = false,
  });

  final Wird wird;
  final VoidCallback? onOptions;
  final ValueChanged<int>? onDetails;
  final bool initialCompleted;

  final int Function(int step)? countForStep;
  final Future<void> Function()? onRestart;

  /// Usually `Theme.of(context).brightness == Brightness.dark`.
  final bool dark;

  /// Where the reader left off: index in `wird.steps` and its count.
  final int initialStep, initialCount;

  /// Pass the bead saved by the misbaha page, so both pages share one choice.
  final BeadStyle style;
  final bool vibration;

  /// Arrow button. Null calls Navigator.maybePop.
  final VoidCallback? onBack;

  /// After every repetition, and once with count 0 when a new step opens.
  final void Function(int step, int count)? onProgress;

  /// Once, when the wird strand starts closing into a misbaha.
  final VoidCallback? onFinished;

  /// "تم" on the last page. Null does the same as [onBack].
  final VoidCallback? onDone;
  final ValueChanged<BeadStyle>? onStyleSaved;

  /// Gives tests and other widgets (audio, details) access to the reader.
  final ValueChanged<WirdController>? onController;

  @override
  State<WirdScreen> createState() => _WirdScreenState();
}

class _WirdScreenState extends State<WirdScreen>
    with SingleTickerProviderStateMixin {
  MisbahaAssets? _assets;
  late final WirdController c = WirdController(
    vsync: this,
    wird: widget.wird,
    step: widget.initialStep,
    count: widget.initialCount,
    style: widget.style,
    vibration: widget.vibration,
    onProgress: widget.onProgress,
    onFinished: widget.onFinished,
    countForStep: widget.countForStep,
  );

  @override
  void initState() {
    super.initState();
    if (widget.initialCompleted) c.restoreCompleted();
    if (MushafFonts.has(MushafFonts.hafs)) {
      _assets = MisbahaAssets.loaded;
    }
    Future.wait<Object?>([MisbahaAssets.load(), MushafFonts.load()]).then((r) {
      if (!mounted) return;
      setState(() => _assets = r.first! as MisbahaAssets);
      widget.onController?.call(c);
    });
  }

  @override
  void didUpdateWidget(covariant WirdScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    c.vibration = widget.vibration;
    if (widget.style != oldWidget.style) c.setStyle(widget.style);
  }

  void _back() {
    if (c.picking) return c.closeStyles(save: false);
    widget.onBack != null ? widget.onBack!() : Navigator.maybePop(context);
  }

  void _saveStyle() {
    c.closeStyles(save: true);
    widget.onStyleSaved?.call(c.style);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    c.reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = TasbeehTheme.of(dark: widget.dark);
    final safe = MediaQuery.paddingOf(context);
    final page = Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle(
        style: theme.sans(15),
        child: LayoutBuilder(
          builder: (context, box) {
            final k = math.min(box.maxWidth / 390, box.maxHeight / 800);
            final stage = Size(box.maxWidth / k, box.maxHeight / k);
            return MediaQuery.withNoTextScaling(
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: stage,
                  child: AnimatedBuilder(
                    animation: c,
                    builder: (context, _) =>
                        _stage(theme, stage, safe.top / k, safe.bottom / k),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    return ListenableBuilder(
      listenable: c,
      builder: (context, child) => PopScope(
        canPop: !c.picking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) c.closeStyles(save: false);
        },
        child: child!,
      ),
      child: page,
    );
  }

  Widget _stage(
    TasbeehTheme theme,
    Size size,
    double safeTop,
    double safeBottom,
  ) {
    final assets = _assets;
    final end = c.ending;
    final ui = end == null ? 1.0 : WirdEnding.uiOpacity(end);
    final message = end == null ? 0.0 : WirdEnding.message(end);
    final buttons = end == null ? 0.0 : WirdEnding.buttons(end);
    final dy = (size.height - 844) / 2;
    final apex = c.apex + dy;
    final low = Misbaha.clamp01(
      (c.apex - Strand.apexBeads) / (Strand.apexOnce - Strand.apexBeads),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => c.tap(d.localPosition),
      onLongPress: widget.onDetails == null
          ? null
          : () => widget.onDetails!(c.index),
      onHorizontalDragStart: (_) => c.dragStart(),
      onHorizontalDragUpdate: (d) => c.dragUpdate(d.delta.dx),
      onHorizontalDragEnd: (d) =>
          c.dragEnd(fling: (d.primaryVelocity ?? 0) < -250),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Ground(
                theme: theme,
                from: c.previousStyle,
                to: c.style,
                blend: c.blend,
                center: end == null
                    ? apex + 40
                    : Misbaha.lerp(apex + 40, 338 + dy, WirdEnding.bend(end)),
              ),
            ),
          ),
          if (assets != null)
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: StrandPainter(
                    c: c,
                    assets: assets,
                    dark: theme.dark,
                    ink: theme.text,
                    dx: (size.width - 390) / 2,
                    dy: dy,
                  ),
                ),
              ),
            ),
          if (c.ripple case final double p?)
            if (c.rippleAt case final Offset o?)
              Positioned(
                left: o.dx - 35,
                top: o.dy - 35,
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: .5 + 1.1 * p,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.text.withAlpha(
                          (.16 * (1 - p) * 255).round(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

          // The dhikr itself.
          if (assets != null && !c.empty && end == null)
            Positioned(
              left: 26,
              right: 26,
              top: 140 + c.textShift,
              height:
                  c.restingApex +
                  dy -
                  140 -
                  (c.restingApex > Strand.apexBeads ? 26 : 52),
              child: Opacity(
                opacity: c.textOpacity.clamp(0.0, 1.0),
                child: DhikrText(
                  key: ValueKey(c.step.id),
                  step: c.step,
                  theme: theme,
                ),
              ),
            ),

          // Count, or a quiet hint.
          if (!c.empty && end == null)
            Positioned(
              left: 0,
              right: 0,
              top: apex + Misbaha.lerp(92, 40, low),
              child: Opacity(
                opacity: c.textOpacity.clamp(0.0, 1.0),
                child: _status(theme),
              ),
            ),

          // Top bar.
          Positioned(
            top: math.max(52, safeTop + 6),
            left: 18,
            right: 18,
            child: Opacity(
              opacity: ui,
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _Round(
                      theme,
                      onTap: _back,
                      label: 'رجوع',
                      child: TasbeehIcon(
                        TasbeehGlyph.back,
                        color: theme.text,
                        size: 19,
                        stroke: 2,
                      ),
                    ),
                    GestureDetector(
                      key: const ValueKey("adhkar-focus-options"),
                      onTap: widget.onOptions,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            c.wird.title,
                            style: theme.serif(18, height: 1.35),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${c.step.slot + 1}',
                                  style: theme.number(
                                    13,
                                    color: theme.textFaint,
                                  ),
                                ),
                                const TextSpan(text: ' من '),
                                TextSpan(
                                  text: '${c.wird.slots}',
                                  style: theme.number(
                                    13,
                                    color: theme.textFaint,
                                  ),
                                ),
                              ],
                            ),
                            style: theme.sans(13, color: theme.textFaint),
                          ),
                        ],
                      ),
                    ),
                    _Round(
                      theme,
                      onTap: c.openStyles,
                      label: 'شكل السبحة',
                      child: Image.asset(
                        c.style.beadAsset,
                        width: 26,
                        height: 26,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Previous and next.
          Positioned(
            left: 18,
            right: 18,
            bottom: math.max(34, safeBottom + 4),
            child: IgnorePointer(
              ignoring: end != null,
              child: Opacity(
                opacity: ui,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _Nav(
                      theme,
                      'السابق',
                      back: true,
                      enabled: c.index > 0,
                      onTap: () => c.go(-1),
                    ),
                    _Nav(
                      theme,
                      'التالي',
                      back: false,
                      enabled: c.index < c.wird.steps.length - 1,
                      onTap: () => c.go(1),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // The end of the wird.
          if (end != null)
            Positioned(
              left: 0,
              right: 0,
              top: 272 + dy + 14 * (1 - message),
              child: IgnorePointer(
                child: Opacity(
                  opacity: message,
                  child: Column(
                    children: [
                      Text('تقبّل الله منك', style: theme.serif(34)),
                      const SizedBox(height: 6),
                      Text(
                        'أتممت ${c.wird.title}',
                        style: theme.sans(
                          15.5,
                          color: theme.textSoft,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (end != null)
            Positioned(
              left: 24,
              right: 24,
              bottom: math.max(42, safeBottom + 8) - 20 * (1 - buttons),
              child: IgnorePointer(
                ignoring: buttons < .5,
                child: Opacity(
                  opacity: buttons,
                  child: Column(
                    children: [
                      TasbeehButton(
                        theme: theme,
                        label: 'تم',
                        onTap: widget.onDone ?? _back,
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () async {
                          await widget.onRestart?.call();
                          if (mounted) c.jump(0);
                        },
                        child: SizedBox(
                          height: 46,
                          child: Center(
                            child: Text(
                              'اقرأها مرة أخرى',
                              style: theme.sans(
                                15,
                                bold: true,
                                color: theme.textSoft,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Bead picker. While it is open nothing behind it counts.
          if (c.picking)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onHorizontalDragStart: (_) {},
              ),
            ),
          AnimatedPositioned(
            duration: c.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 460),
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            bottom: c.picking ? 0 : -(BeadPickerSheet.height + safeBottom + 60),
            child: ExcludeSemantics(
              excluding: !c.picking,
              child: BeadPickerSheet(
                theme: theme,
                style: c.style,
                bottomInset: math.max(34, safeBottom),
                onStyle: c.setStyle,
                onSave: _saveStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _status(TasbeehTheme theme) {
    final n = c.step.count;
    final hint = theme.sans(13.5, color: theme.textFaint);
    if (n == 1) {
      final step = c.step;
      return IgnorePointer(
        child: Text(
          step.rounds > 1
              ? 'المرة ${step.round} من ${step.rounds}، انقر بعد القراءة'
              : 'انقر بعد القراءة',
          textAlign: TextAlign.center,
          style: hint,
        ),
      );
    }
    if (Strand.flows(n)) {
      return IgnorePointer(
        child: Column(
          children: [
            Transform.scale(
              scale: c.numberScale,
              child: Text('${c.count}', style: theme.number(64, spacing: -2)),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'من '),
                  TextSpan(
                    text: '$n',
                    style: theme.number(15.5, color: theme.textSoft),
                  ),
                ],
              ),
              style: theme.sans(15.5, color: theme.textSoft),
            ),
          ],
        ),
      );
    }
    final left = n - c.count;
    final words = c.count == 0
        ? (n == 2 ? 'مرتان' : '$n مرات')
        : switch (left) {
            0 => 'تمّ',
            1 => 'باقي مرة',
            2 => 'باقي مرتان',
            _ => 'باقي $left مرات',
          };
    return IgnorePointer(
      child: Column(
        children: [
          Transform.scale(
            scale: c.numberScale,
            child: Text(words, style: theme.serif(22)),
          ),
          const SizedBox(height: 2),
          Text('انقر في أي مكان، أو اسحب الحبة', style: hint),
        ],
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(
    this.theme, {
    required this.onTap,
    required this.label,
    required this.child,
  });

  final TasbeehTheme theme;
  final VoidCallback onTap;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: theme.fill),
        child: child,
      ),
    ),
  );
}

class _Nav extends StatelessWidget {
  const _Nav(
    this.theme,
    this.label, {
    required this.back,
    required this.enabled,
    required this.onTap,
  });

  final TasbeehTheme theme;
  final String label;
  final bool back, enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = RotatedBox(
      quarterTurns: back ? 0 : 2,
      child: TasbeehIcon(
        TasbeehGlyph.back,
        color: theme.textSoft,
        size: 16,
        stroke: 2.2,
      ),
    );
    final text = Text(
      label,
      style: theme.sans(14.5, bold: true, color: theme.textSoft),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : () {},
        child: Opacity(
          opacity: enabled ? 1 : .35,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (back) ...[icon, const SizedBox(width: 6)],
                text,
                if (!back) ...[const SizedBox(width: 6), icon],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Same ground as the misbaha page, with its light behind the strand.
class _Ground extends CustomPainter {
  const _Ground({
    required this.theme,
    required this.from,
    required this.to,
    required this.blend,
    required this.center,
  });

  final TasbeehTheme theme;
  final BeadStyle from, to;
  final double blend, center;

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
    Color tint(BeadStyle s) =>
        Color(theme.dark ? s.ambientDark : s.ambientLight);
    double strength(BeadStyle s) =>
        theme.dark ? s.ambientDarkOpacity : s.ambientLightOpacity;
    final color = Color.lerp(tint(from), tint(to), blend)!;
    final a = Misbaha.lerp(strength(from), strength(to), blend) * 255;
    final spot = Rect.fromCircle(
      center: Offset(size.width / 2, center),
      radius: 330,
    );
    canvas.drawRect(
      spot,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withAlpha(a.round()),
            color.withAlpha((a * .3).round()),
            color.withAlpha(0),
          ],
          stops: const [0, .58, 1],
        ).createShader(spot),
    );
  }

  @override
  bool shouldRepaint(_Ground old) =>
      old.theme != theme ||
      old.from != from ||
      old.to != to ||
      old.blend != blend ||
      old.center != center;
}
