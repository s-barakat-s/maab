import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../domain/calendar_days.dart';
import '../../domain/calendar_words.dart';
import '../../domain/moon_phase.dart';
import '../calendar_controller.dart';
import '../calendar_style.dart';
import '../painters/moon_painter.dart';

/// The nights around the chosen one. The capsule stays in the middle and the
/// days slide under it.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.controller,
    required this.style,
    required this.unit,
  });

  final CalendarController controller;
  final CalendarStyle style;
  final double unit;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  CalendarController get c => widget.controller;
  double get _cell => CalendarLayout.weekCell * widget.unit;

  late int _middle = c.position.value.round();

  @override
  void initState() {
    super.initState();
    c.position.addListener(_onMove);
  }

  @override
  void dispose() {
    c.position.removeListener(_onMove);
    super.dispose();
  }

  /// The days are only rebuilt when another one reaches the middle.
  void _onMove() {
    final middle = c.position.value.round();
    if (middle != _middle) setState(() => _middle = middle);
  }

  @override
  Widget build(BuildContext context) {
    final height = 92 * widget.unit;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => c.dragStart(),
        // To the right the later days come in, as the week is read.
        onHorizontalDragUpdate: (d) {
          final before = c.selected.value;
          c.dragBy(d.delta.dx / _cell);
          if (c.selected.value != before) HapticFeedback.selectionClick();
        },
        onHorizontalDragEnd: (d) =>
            c.dragEnd(d.velocity.pixelsPerSecond.dx / _cell),
        onHorizontalDragCancel: () => c.dragEnd(0),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) {
              final around = (box.maxWidth / 2 / _cell).ceil() + 1;
              return ClipRect(
                clipper: const _SidesOnly(),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.style.week,
                        borderRadius: BorderRadius.circular(26 * widget.unit),
                        boxShadow: widget.style.weekShadow,
                      ),
                      child: SizedBox(width: _cell, height: height),
                    ),
                    AnimatedBuilder(
                      animation: c.position,
                      builder: (context, child) => Transform.translate(
                        offset: Offset((c.position.value - _middle) * _cell, 0),
                        child: child,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          for (
                            var day = _middle - around;
                            day <= _middle + around;
                            day++
                          )
                            if (CalendarDays.clamp(day) == day)
                              Transform.translate(
                                key: ValueKey(day),
                                offset: Offset((_middle - day) * _cell, 0),
                                child: _Night(
                                  day: day,
                                  chosen: day == _middle,
                                  style: widget.style,
                                  unit: widget.unit,
                                  width: _cell,
                                  onTap: () => c.show(day),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Cuts the days at the sides and leaves room for the capsule's shadow.
class _SidesOnly extends CustomClipper<Rect> {
  const _SidesOnly();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -60, size.width, size.height + 60);

  @override
  bool shouldReclip(_SidesOnly old) => false;
}

class _Night extends StatelessWidget {
  const _Night({
    required this.day,
    required this.chosen,
    required this.style,
    required this.unit,
    required this.width,
    required this.onTap,
  });

  final int day;
  final bool chosen;
  final CalendarStyle style;
  final double unit, width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hijri = CalendarDays.hijri(day);
    return Semantics(
      button: true,
      selected: chosen,
      label: '${hijri.day} ${hijri.monthName}، ${CalendarWords.gregorian(day)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          height: 92 * unit,
          child: Column(
            children: [
              SizedBox(height: 10 * unit),
              Text(
                CalendarWords.letter(day),
                style: style.sans(12 * unit, color: style.faint),
              ),
              SizedBox(height: 7 * unit),
              SmallMoon(
                phase: MoonPhase.ofHijriDay(hijri.day),
                tones: style.moon,
                size: 26 * unit,
              ),
              SizedBox(height: 5 * unit),
              Text(
                '${hijri.day}',
                style: style.number(
                  14 * unit,
                  weight: chosen ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
