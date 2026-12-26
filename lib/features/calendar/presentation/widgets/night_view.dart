import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../domain/calendar_days.dart';
import '../../domain/calendar_words.dart';
import '../../domain/hijri_occasions.dart';
import '../calendar_controller.dart';
import '../calendar_style.dart';
import 'occasion_list.dart';
import 'week_strip.dart';

/// قمر الليلة: the words under the big moon, the week, and what is coming.
class NightView extends StatelessWidget {
  const NightView({
    super.key,
    required this.controller,
    required this.scroll,
    required this.occasions,
    required this.style,
    required this.unit,
    required this.bottom,
  });

  final CalendarController controller;
  final ScrollController scroll;
  final List<HijriOccasion> occasions;
  final CalendarStyle style;
  final double unit, bottom;

  /// A swipe this long over the moon is one night.
  static const _swipe = 120.0;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return SingleChildScrollView(
      controller: scroll,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => c.dragStart(),
            onHorizontalDragUpdate: (d) {
              final before = c.selected.value;
              c.dragBy(d.delta.dx / (_swipe * unit));
              if (c.selected.value != before) HapticFeedback.selectionClick();
            },
            onHorizontalDragEnd: (d) =>
                c.dragEnd(d.velocity.pixelsPerSecond.dx / (_swipe * unit)),
            onHorizontalDragCancel: () => c.dragEnd(0),
            child: Padding(
              padding: EdgeInsets.only(top: 318 * unit, bottom: 29 * unit),
              child: AnimatedBuilder(
                animation: c.position,
                builder: (context, _) => _words(c.label),
              ),
            ),
          ),
          WeekStrip(controller: c, style: style, unit: unit),
          SizedBox(height: 18 * unit),
          Center(
            child: SizedBox(
              width: CalendarLayout.width * unit,
              child: OccasionList(
                occasions: occasions,
                style: style,
                unit: unit,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _words(NightLabel label) {
    final hijri = CalendarDays.hijri(label.day);
    Color fade(Color color, double opacity) =>
        color.withValues(alpha: color.a * opacity);
    return Column(
      children: [
        SizedBox(
          height: 116 * unit,
          child: Center(
            child: Text(
              '${hijri.day}',
              textScaler: TextScaler.noScaling,
              style: style.number(
                104 * unit,
                height: 1,
                spacing: -3 * unit,
                color: fade(style.ink, label.opacity),
              ),
            ),
          ),
        ),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Column(
            children: [
              Text(
                hijri.monthName,
                style: style.serif(
                  34 * unit,
                  color: fade(style.ink, label.monthOpacity),
                ),
              ),
              SizedBox(height: 4 * unit),
              Text(
                CalendarWords.gregorian(label.day),
                style: style.sans(
                  15 * unit,
                  color: fade(style.soft, label.opacity),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
