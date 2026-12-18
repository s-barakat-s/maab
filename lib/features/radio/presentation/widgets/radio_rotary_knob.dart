import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

typedef RadioRotaryStep = bool Function(int direction);

class RadioRotaryKnob extends StatefulWidget {
  const RadioRotaryKnob({
    required this.tokens,
    required this.semanticLabel,
    required this.value,
    required this.onStep,
    required this.onCommit,
    required this.onCancel,
    required this.centerIcon,
    this.onCenterTap,
    this.centerSelected = false,
    this.size = 112,
    this.detentRadians = math.pi / 10,
    this.minimumLabel,
    this.maximumLabel,
    this.semanticValue,
    this.enabled = true,
    super.key,
  });

  final RadioVisualTokens tokens;
  final String semanticLabel;
  final double value;
  final RadioRotaryStep onStep;
  final VoidCallback onCommit;
  final VoidCallback onCancel;
  final IconData centerIcon;
  final VoidCallback? onCenterTap;
  final bool centerSelected;
  final double size;
  final double detentRadians;
  final String? minimumLabel;
  final String? maximumLabel;
  final String? semanticValue;
  final bool enabled;

  @override
  State<RadioRotaryKnob> createState() => _RadioRotaryKnobState();
}

class _RadioRotaryKnobState extends State<RadioRotaryKnob> {
  int? _pointer;
  double? _previousAngle;
  double _accumulated = 0;
  Offset? _downPosition;
  bool _moved = false;
  bool _centerCandidate = false;
  bool _pressed = false;
  bool _focused = false;

  double _angleFor(Offset position) {
    final center = Offset(widget.size / 2, widget.size / 2);
    final offset = position - center;
    return math.atan2(offset.dy, offset.dx);
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null || !widget.enabled) return;
    setState(() => _pressed = true);
    final center = Offset(widget.size / 2, widget.size / 2);
    final distance = (event.localPosition - center).distance;
    _pointer = event.pointer;
    _downPosition = event.localPosition;
    _centerCandidate = distance <= widget.size * .27;
    _previousAngle = distance <= widget.size * .17
        ? null
        : _angleFor(event.localPosition);
    _accumulated = 0;
    _moved = false;
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    final down = _downPosition;
    if (down != null && (event.localPosition - down).distance > 8) {
      _moved = true;
      _centerCandidate = false;
    }
    final previous = _previousAngle;
    if (previous == null) return;
    final angle = _angleFor(event.localPosition);
    var delta = angle - previous;
    if (delta > math.pi) delta -= math.pi * 2;
    if (delta < -math.pi) delta += math.pi * 2;
    _previousAngle = angle;
    _accumulated += delta;
    while (_accumulated.abs() >= widget.detentRadians) {
      final direction = _accumulated > 0 ? 1 : -1;
      _accumulated -= widget.detentRadians * direction;
      if (widget.onStep(direction)) _moved = true;
    }
  }

  void _up(PointerUpEvent event) {
    if (_pointer != event.pointer) return;
    if (_centerCandidate && !_moved) {
      widget.onCenterTap?.call();
    } else if (_moved) {
      widget.onCommit();
    }
    _reset();
  }

  void _cancel(PointerCancelEvent event) {
    if (_pointer != event.pointer) return;
    if (_moved) widget.onCancel();
    _reset();
  }

  void _reset() {
    if (_pressed && mounted) setState(() => _pressed = false);
    _pointer = null;
    _previousAngle = null;
    _downPosition = null;
    _accumulated = 0;
    _moved = false;
    _centerCandidate = false;
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value.clamp(0.0, 1.0).toDouble();
    final size = widget.size;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (size * dpr).round().clamp(96, 640);
    final iconColor = !widget.enabled
        ? widget.tokens.keyMuted.withValues(alpha: .55)
        : widget.centerSelected
        ? widget.tokens.cabinetTop
        : widget.tokens.keyText;
    return Semantics(
      slider: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      value: widget.semanticValue ?? '${(value * 100).round()}٪',
      increasedValue: widget.maximumLabel,
      decreasedValue: widget.minimumLabel,
      onIncrease: widget.enabled && value < 1
          ? () {
              if (widget.onStep(1)) widget.onCommit();
            }
          : null,
      onDecrease: widget.enabled && value > 0
          ? () {
              if (widget.onStep(-1)) widget.onCommit();
            }
          : null,
      onTap: widget.enabled ? widget.onCenterTap : null,
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: RawGestureDetector(
          gestures: <Type, GestureRecognizerFactory>{
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: SizedBox.square(
              dimension: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Static brass body: contact shadow + asset (procedural
                  // fallback). Isolated so gestures/timer ticks never
                  // repaint or re-decode it.
                  RepaintBoundary(
                    child: AnimatedScale(
                      scale: _pressed ? .982 : 1,
                      duration: const Duration(milliseconds: 90),
                      curve: Curves.easeOut,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            painter: _KnobShadowPainter(
                              pressed: _pressed,
                              focused: _focused,
                              tokens: widget.tokens,
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(size * .055),
                            child: Opacity(
                              opacity: widget.enabled ? 1 : .45,
                              child: Image.asset(
                                'assets/images/radio/materials/'
                                'radio_brass_knob.webp',
                                fit: BoxFit.contain,
                                cacheWidth: cacheWidth,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                                errorBuilder: (context, error, stackTrace) =>
                                    CustomPaint(
                                      painter: _RotaryKnobPainter(
                                        tokens: widget.tokens,
                                        value: value,
                                        centerSelected: widget.centerSelected,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                          // Bright polished-brass sheen from the
                          // upper-left, static over the asset.
                          IgnorePointer(
                            child: Padding(
                              padding: EdgeInsets.all(size * .055),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    center: const Alignment(-.45, -.55),
                                    radius: 1.05,
                                    colors: [
                                      Colors.white.withValues(alpha: .26),
                                      Colors.white.withValues(alpha: .05),
                                      Colors.transparent,
                                    ],
                                    stops: const [0, .45, .75],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_pressed)
                            Center(
                              child: Container(
                                width: size * .89,
                                height: size * .89,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    center: const Alignment(.25, .35),
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: .14),
                                    ],
                                    stops: const [.62, 1],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  // Dynamic engraved indicator only; baked lighting in the
                  // asset never rotates.
                  RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: value),
                      duration: const Duration(milliseconds: 110),
                      curve: Curves.easeOut,
                      builder: (context, animatedValue, _) => CustomPaint(
                        painter: _KnobIndicatorPainter(
                          tokens: widget.tokens,
                          value: animatedValue,
                          enabled: widget.enabled,
                        ),
                      ),
                    ),
                  ),
                  // Upright engraved center icon.
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Transform.translate(
                          offset: Offset(0, size * .008),
                          child: Icon(
                            widget.centerIcon,
                            size: size * .27,
                            color: Colors.white.withValues(alpha: .45),
                          ),
                        ),
                        Icon(
                          widget.centerIcon,
                          size: size * .27,
                          color: iconColor,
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
    );
  }
}

class _KnobShadowPainter extends CustomPainter {
  const _KnobShadowPainter({
    required this.pressed,
    required this.focused,
    required this.tokens,
  });

  final bool pressed;
  final bool focused;
  final RadioVisualTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, radius * (pressed ? .055 : .09)),
        width: radius * 1.72,
        height: radius * 1.64,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: pressed ? .30 : .40)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          radius * (pressed ? .04 : .055),
        ),
    );
    if (focused) {
      canvas.drawCircle(
        center,
        radius * .955,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.6, radius * .028)
          ..color = tokens.brassHighlight.withValues(alpha: .95),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _KnobShadowPainter oldDelegate) =>
      oldDelegate.pressed != pressed ||
      oldDelegate.focused != focused ||
      oldDelegate.tokens != tokens;
}

class _KnobIndicatorPainter extends CustomPainter {
  const _KnobIndicatorPainter({
    required this.tokens,
    required this.value,
    required this.enabled,
  });

  final RadioVisualTokens tokens;
  final double value;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final angle = -math.pi * .75 + value * math.pi * 1.5;
    Offset at(double r, [double dy = 0]) => Offset(
      center.dx + math.cos(angle) * r,
      center.dy + math.sin(angle) * r + dy,
    );
    final width = math.max(2.4, radius * .058);
    // Engraved recess: pale lower lip, then dark-green marker.
    canvas.drawLine(
      at(radius * .64, width * .34),
      at(radius * .79, width * .34),
      Paint()
        ..color = Colors.white.withValues(alpha: .5)
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      at(radius * .64),
      at(radius * .79),
      Paint()
        ..color = tokens.cabinetBottom.withValues(alpha: enabled ? .96 : .45)
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _KnobIndicatorPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.enabled != enabled ||
      oldDelegate.tokens != tokens;
}

/// Curved rotation guidance drawn above a knob (decorative only).
class RadioKnobGuidance extends StatelessWidget {
  const RadioKnobGuidance({
    required this.tokens,
    required this.volume,
    required this.width,
    this.height = 16,
    super.key,
  });

  final RadioVisualTokens tokens;
  final bool volume;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = tokens.ivoryKey.withValues(alpha: .88);
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _GuidanceArcPainter(color: color, arrows: !volume),
              ),
            ),
            if (volume) ...[
              Positioned(
                left: 0,
                top: 0,
                child: Text(
                  '−',
                  style: TextStyle(
                    color: color,
                    fontSize: height * .95,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: Text(
                  '+',
                  style: TextStyle(
                    color: color,
                    fontSize: height * .95,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GuidanceArcPainter extends CustomPainter {
  const _GuidanceArcPainter({required this.color, required this.arrows});

  final Color color;
  final bool arrows;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      size.width * .07,
      size.height * .18,
      size.width * .86,
      size.height * 1.55,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.3, size.height * .09)
      ..strokeCap = StrokeCap.round
      ..color = color;
    const start = math.pi * 1.14;
    const sweep = math.pi * .72;
    canvas.drawArc(rect, start, sweep, false, paint);
    if (!arrows) return;
    void arrowHead(double angle, bool clockwise) {
      final center = rect.center;
      final point = Offset(
        center.dx + math.cos(angle) * rect.width / 2,
        center.dy + math.sin(angle) * rect.height / 2,
      );
      final tangent = angle + (clockwise ? math.pi / 2 : -math.pi / 2);
      final head = size.height * .42;
      final direction = Offset(math.cos(tangent), math.sin(tangent));
      final normal = Offset(-direction.dy, direction.dx);
      final base = point - direction * head;
      final arrow = Path()
        ..moveTo(point.dx, point.dy)
        ..lineTo(
          base.dx + normal.dx * head * .46,
          base.dy + normal.dy * head * .46,
        )
        ..lineTo(
          base.dx - normal.dx * head * .46,
          base.dy - normal.dy * head * .46,
        )
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
    }

    arrowHead(start, false);
    arrowHead(start + sweep, true);
  }

  @override
  bool shouldRepaint(covariant _GuidanceArcPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.arrows != arrows;
}

class _RotaryKnobPainter extends CustomPainter {
  const _RotaryKnobPainter({
    required this.tokens,
    required this.value,
    required this.centerSelected,
  });

  final RadioVisualTokens tokens;
  final double value;
  final bool centerSelected;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final outerRadius = radius * .88;
    final outerRect = Rect.fromCircle(center: center, radius: outerRadius);

    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, radius * .09),
        width: outerRadius * 1.86,
        height: outerRadius * 1.78,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: .40)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .055),
    );

    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            tokens.brass,
            tokens.brassHighlight,
            Color.lerp(tokens.brass, tokens.woodFrameDark, .26)!,
            tokens.brassHighlight,
            tokens.brass,
          ],
          stops: const [0, .22, .5, .76, 1],
          transform: const GradientRotation(-math.pi / 3),
        ).createShader(outerRect),
    );
    canvas.drawCircle(
      center,
      radius * .835,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .055
        ..color = tokens.woodFrameDark.withValues(alpha: .72),
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * .80),
      math.pi * 1.06,
      math.pi * .82,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .025
        ..strokeCap = StrokeCap.round
        ..color = tokens.brassHighlight.withValues(alpha: .88),
    );

    final engravingDark = Paint()
      ..color = tokens.woodFrameDark.withValues(alpha: .58)
      ..strokeWidth = math.max(.55, radius * .012)
      ..strokeCap = StrokeCap.butt;
    final engravingLight = Paint()
      ..color = tokens.brassHighlight.withValues(alpha: .62)
      ..strokeWidth = math.max(.45, radius * .009)
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < 48; i++) {
      final angle = i * math.pi * 2 / 48;
      final inner = Offset(
        center.dx + math.cos(angle) * radius * .705,
        center.dy + math.sin(angle) * radius * .705,
      );
      final outer = Offset(
        center.dx + math.cos(angle) * radius * .785,
        center.dy + math.sin(angle) * radius * .785,
      );
      canvas.drawLine(inner, outer, engravingDark);
      final highlightAngle = angle + math.pi / 240;
      canvas.drawLine(
        Offset(
          center.dx + math.cos(highlightAngle) * radius * .705,
          center.dy + math.sin(highlightAngle) * radius * .705,
        ),
        Offset(
          center.dx + math.cos(highlightAngle) * radius * .785,
          center.dy + math.sin(highlightAngle) * radius * .785,
        ),
        engravingLight,
      );
    }

    final faceRadius = radius * .65;
    final faceRect = Rect.fromCircle(center: center, radius: faceRadius);
    canvas.drawCircle(
      center,
      faceRadius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.32, -.38),
          radius: 1.05,
          colors: [
            Color.lerp(tokens.ivoryKey, Colors.white, .22)!,
            tokens.brassHighlight,
            tokens.brass,
          ],
          stops: const [0, .56, 1],
        ).createShader(faceRect),
    );
    canvas.drawCircle(
      center,
      faceRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .032
        ..color = tokens.woodFrameDark.withValues(alpha: .82),
    );
    canvas.drawCircle(
      center,
      radius * .595,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .014
        ..color = tokens.brassHighlight.withValues(alpha: .70),
    );

    final angle = -math.pi * .75 + value * math.pi * 1.5;
    final start = Offset(
      center.dx + math.cos(angle) * radius * .47,
      center.dy + math.sin(angle) * radius * .47,
    );
    final end = Offset(
      center.dx + math.cos(angle) * radius * .59,
      center.dy + math.sin(angle) * radius * .59,
    );
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = tokens.cabinetBottom
        ..strokeWidth = math.max(2.2, radius * .052)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      end,
      math.max(1.8, radius * .038),
      Paint()..color = tokens.cabinetBottom,
    );
  }

  @override
  bool shouldRepaint(covariant _RotaryKnobPainter oldDelegate) =>
      oldDelegate.tokens != tokens ||
      oldDelegate.value != value ||
      oldDelegate.centerSelected != centerSelected;
}

class RadioStationKnob extends StatelessWidget {
  const RadioStationKnob({
    required this.scope,
    required this.tokens,
    required this.onToggleFavorite,
    this.size = 112,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioVisualTokens tokens;
  final VoidCallback onToggleFavorite;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope,
    builder: (context, _) {
      final stations = scope.tuningStations;
      final index = scope.selectedTuningIndex;
      final favorite =
          scope.selectedStation != null &&
          scope.repository.favoriteStationIds.contains(
            scope.selectedStation!.stationId,
          );
      final value = stations.length <= 1 || index < 0
          ? 0.0
          : index / (stations.length - 1);
      return RadioRotaryKnob(
        tokens: tokens,
        semanticLabel: 'مقبض اختيار الإذاعة، ${scope.tuningLabel}',
        value: value,
        size: size,
        centerIcon: favorite
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
        centerSelected: favorite,
        enabled: stations.isNotEmpty,
        onCenterTap: scope.selectedStation == null ? null : onToggleFavorite,
        minimumLabel: 'المحطة السابقة',
        maximumLabel: 'المحطة التالية',
        semanticValue: stations.isEmpty
            ? 'لا توجد محطات'
            : index < 0
            ? 'اختر محطة'
            : '${index + 1} من ${stations.length}',
        onStep: (direction) {
          if (stations.isEmpty) return false;
          final current = scope.selectedTuningIndex < 0
              ? 0
              : scope.selectedTuningIndex;
          final target = current + direction;
          if (target < 0 || target >= stations.length) return false;
          scope.previewStation(stations[target]);
          scope.requestSelectionHaptic();
          return true;
        },
        onCommit: () => unawaited(scope.commitTuningPreview()),
        onCancel: scope.cancelTuningPreview,
      );
    },
  );
}

class RadioVolumeKnob extends StatefulWidget {
  const RadioVolumeKnob({
    required this.scope,
    required this.tokens,
    this.size = 112,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioVisualTokens tokens;
  final double size;

  @override
  State<RadioVolumeKnob> createState() => _RadioVolumeKnobState();
}

class _RadioVolumeKnobState extends State<RadioVolumeKnob> {
  double? _draft;

  double get _value => _draft ?? widget.scope.settings.volume;

  bool _step(int direction) {
    final currentStep = (_value * 20).round();
    final target = (currentStep + direction).clamp(0, 20);
    if (target == currentStep) return false;
    setState(() => _draft = target / 20);
    unawaited(widget.scope.previewVolume(_draft!));
    widget.scope.requestSelectionHaptic();
    return true;
  }

  void _commit() {
    final value = _draft;
    if (value == null) return;
    setState(() => _draft = null);
    unawaited(
      widget.scope.updateSettings(
        widget.scope.settings.copyWith(volume: value),
      ),
    );
  }

  void _cancel() {
    if (_draft == null) return;
    setState(() => _draft = null);
    unawaited(widget.scope.previewVolume(widget.scope.settings.volume));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.scope,
    builder: (context, _) => RadioRotaryKnob(
      tokens: widget.tokens,
      semanticLabel: 'مقبض مستوى صوت الإذاعة',
      value: _value,
      size: widget.size,
      centerIcon: _value <= 0
          ? Icons.volume_off_rounded
          : Icons.volume_up_rounded,
      minimumLabel: 'خفض الصوت',
      maximumLabel: 'رفع الصوت',
      onStep: _step,
      onCommit: _commit,
      onCancel: _cancel,
    ),
  );
}
