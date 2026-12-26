import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_parts.dart';

import 'appearance_model.dart';
import 'appearance_palette.dart';
import 'appearance_turn.dart';

TextStyle appearanceText(
  double size, {
  required Color color,
  FontWeight weight = FontWeight.w500,
}) => TextStyle(
  fontFamily: AppFonts.thmanyahSans,
  fontSize: size,
  height: 1.4,
  fontWeight: weight,
  color: color,
);

double _part(double t, double begin, double end) =>
    ((t - begin) / (end - begin)).clamp(0.0, 1.0);

/// The five circles. They stand for the colours, or for the prayers while the
/// colour follows them; each circle changes in its own place.
class AppearanceCircles extends StatelessWidget {
  const AppearanceCircles({
    super.key,
    required this.tone,
    required this.turn,
    required this.open,
    required this.prayers,
    required this.following,
    required this.onColor,
  });

  final AppearanceTone tone;
  final ValueListenable<AppearanceTurn> turn;

  /// The page opening, 0 to 1.
  final Animation<double> open;

  /// 0 the colours, 1 the prayers.
  final Animation<double> prayers;
  final bool following;
  final ValueChanged<AppearanceColor> onColor;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([turn, open, prayers]),
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < AppearanceColor.values.length; i++)
              SizedBox(width: 70, child: _circle(i)),
          ],
        ),
        const SizedBox(height: 8),
        _captions(),
      ],
    ),
  );

  Widget _circle(int i) {
    final color = AppearanceColor.values[i];
    final prayer = AppearancePrayer.values[i];
    final arrive = AppearanceMotion.out.transform(
      _part(open.value, .33 + .045 * i, .72 + .045 * i),
    );
    final swap = _part(prayers.value, i * .11, i * .11 + .56);
    final showsPrayer = swap > .5;
    final shown = showsPrayer ? _part(swap, .42, 1) : 1 - _part(swap, 0, .58);
    final ring = turn.value.ring(i) * _part(open.value, .63, .96);
    return HorizonTap(
      onTap: () => onColor(color),
      enabled: !following,
      label: following ? prayer.label : color.label,
      selected: turn.value.to.slot == i,
      sink: .08,
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - arrive)),
        child: SizedBox.square(
          dimension: 52,
          child: CustomPaint(
            painter: _CirclePainter(
              jewel: SkyPalette.of(showsPrayer ? prayer.sky : color.sky).jewel,
              opacity: shown * arrive,
              scale: .55 + .45 * Curves.easeOut.transform(shown),
              ring: ring,
              ringColor: tone.text,
            ),
          ),
        ),
      ),
    );
  }

  Widget _captions() {
    final names = _part(prayers.value, .55, 1);
    final hint = 1 - _part(prayers.value, 0, .35);
    final t = turn.value;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Opacity(
          opacity: hint * _part(open.value, .4, .8),
          child: Text(
            'اسحب لتغيّر اللون',
            style: appearanceText(13.5, color: tone.faint),
          ),
        ),
        ExcludeSemantics(
          child: Opacity(
            opacity: names,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final prayer in AppearancePrayer.values)
                  SizedBox(
                    width: 70,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        prayer.label,
                        style: appearanceText(
                          13.5,
                          color: Color.lerp(
                            tone.faint,
                            tone.text,
                            t.ring(prayer.index),
                          )!,
                          weight: t.ring(prayer.index) > .5
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CirclePainter extends CustomPainter {
  const _CirclePainter({
    required this.jewel,
    required this.opacity,
    required this.scale,
    required this.ring,
    required this.ringColor,
  });

  final (Color, Color, Color) jewel;
  final double opacity, scale, ring;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    if (opacity > 0) {
      final box = Rect.fromCircle(center: center, radius: 20 * scale);
      final (deep, full, pale) = jewel;
      canvas.drawOval(
        box,
        Paint()
          ..shader = ui.Gradient.linear(
            box.topCenter,
            box.bottomCenter,
            [
              for (final c in [deep, full, pale]) c.withValues(alpha: opacity),
            ],
            const [0, .55, 1],
          ),
      );
    }
    if (ring > 0) {
      canvas.drawCircle(
        center,
        25 * (.80 + .20 * ring),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ringColor.withValues(alpha: ringColor.a * ring),
      );
    }
  }

  @override
  bool shouldRepaint(_CirclePainter old) =>
      old.jewel != jewel ||
      old.opacity != opacity ||
      old.scale != scale ||
      old.ring != ring ||
      old.ringColor != ringColor;
}

/// A rounded shape that takes the new colour with the same sweep as the sky,
/// so blue never has to pass through brown to reach gold.
class _SweptPainter extends CustomPainter {
  const _SweptPainter({
    required this.old,
    required this.next,
    required this.blend,
    required this.side,
    this.opacity = 1,
    this.shadow = false,
  });

  /// Top and bottom colours.
  final (Color, Color) old, next;
  final double blend, side, opacity;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final box = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      box,
      Radius.circular(size.height / 2),
    );
    if (shadow) {
      canvas.drawRRect(
        shape.deflate(6).shift(const Offset(0, 9)),
        Paint()
          ..color = Color.lerp(old.$2, next.$2, blend)!.withValues(alpha: .55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    Paint fill((Color, Color) c) => Paint()
      ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
        c.$1.withValues(alpha: opacity),
        c.$2.withValues(alpha: opacity),
      ]);
    if (blend >= 1 || old == next) {
      canvas.drawRRect(shape, fill(next));
      return;
    }
    canvas.drawRRect(shape, fill(old));
    if (blend <= 0) return;
    canvas.saveLayer(box, Paint());
    canvas.drawRRect(shape, fill(next));
    final center = size.width * (1.6 * blend - .3);
    final soft = size.width * .3;
    final from = side > 0 ? center - soft : size.width - center + soft;
    final to = side > 0 ? center + soft : size.width - center - soft;
    canvas.drawRect(
      box,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(Offset(from, 0), Offset(to, 0), const [
          Color(0xFF000000),
          Color(0x00000000),
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweptPainter o) =>
      o.old != old ||
      o.next != next ||
      o.blend != blend ||
      o.side != side ||
      o.opacity != opacity ||
      o.shadow != shadow;
}

/// Light, dark, or as the device.
class AppearanceModes extends StatelessWidget {
  const AppearanceModes({
    super.key,
    required this.tone,
    required this.turn,
    required this.position,
    required this.modes,
    required this.selected,
    required this.onMode,
  });

  final AppearanceTone tone;
  final ValueListenable<AppearanceTurn> turn;

  /// Where the pill is, counted in segments.
  final Animation<double> position;
  final List<AppearanceMode> modes;
  final AppearanceMode selected;
  final ValueChanged<AppearanceMode> onMode;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: tone.fill,
      borderRadius: BorderRadius.circular(26),
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / modes.length;
        return AnimatedBuilder(
          animation: Listenable.merge([turn, position]),
          builder: (context, _) {
            final t = turn.value;
            return Stack(
              children: [
                PositionedDirectional(
                  start: position.value * width,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: CustomPaint(
                    painter: _SweptPainter(
                      old: tone.pill(t.from.sky),
                      next: tone.pill(t.to.sky),
                      blend: t.blend,
                      side: t.side,
                      shadow: !tone.dark,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < modes.length; i++)
                      Expanded(child: _segment(i)),
                  ],
                ),
              ],
            );
          },
        );
      },
    ),
  );

  Widget _segment(int i) {
    final near = (1 - (position.value - i).abs()).clamp(0.0, 1.0);
    return HorizonTap(
      onTap: () => onMode(modes[i]),
      label: modes[i].label,
      selected: modes[i] == selected,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              modes[i].label,
              maxLines: 1,
              style: appearanceText(
                14.5,
                color: Color.lerp(tone.soft, tone.onPill, near)!,
                weight: near > .5 ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row with a switch that wears the chosen colour.
class AppearanceSwitchRow extends StatelessWidget {
  const AppearanceSwitchRow({
    super.key,
    required this.tone,
    required this.turn,
    required this.position,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final AppearanceTone tone;
  final ValueListenable<AppearanceTurn> turn;
  final Animation<double> position;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: appearanceText(15.5, color: tone.text),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 50,
                height: 30,
                child: AnimatedBuilder(
                  animation: Listenable.merge([turn, position]),
                  builder: (context, _) {
                    final t = turn.value;
                    final on = position.value;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: tone.fill,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: CustomPaint(
                        painter: _SweptPainter(
                          old: (tone.track(t.from.sky), tone.track(t.from.sky)),
                          next: (tone.track(t.to.sky), tone.track(t.to.sky)),
                          blend: t.blend,
                          side: t.side,
                          opacity: on,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional(2 * on - 1, 0),
                          child: Container(
                            width: 24,
                            height: 24,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFFFFF),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 5,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
