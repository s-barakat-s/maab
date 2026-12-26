import 'package:flutter/widgets.dart';

import '../../domain/hijri_occasions.dart';
import '../calendar_style.dart';

/// What is coming, under both views.
class OccasionList extends StatelessWidget {
  const OccasionList({
    super.key,
    required this.occasions,
    required this.style,
    required this.unit,
  });

  final List<HijriOccasion> occasions;
  final CalendarStyle style;
  final double unit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 24 * unit),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, occasion) in occasions.indexed)
          _Row(
            occasion: occasion,
            style: style,
            unit: unit,
            last: i == occasions.length - 1,
          ),
        SizedBox(height: 14 * unit),
        Text(
          'المواعيد بحساب أم القرى، وقد تختلف يومًا بحسب الرؤية.',
          textAlign: TextAlign.center,
          style: style.sans(12.5 * unit, color: style.faint),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.occasion,
    required this.style,
    required this.unit,
    required this.last,
  });

  final HijriOccasion occasion;
  final CalendarStyle style;
  final double unit;
  final bool last;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      constraints: BoxConstraints(minHeight: 62 * unit),
      padding: EdgeInsets.symmetric(vertical: 6 * unit),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: style.line)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(occasion.name, style: style.serif(17.5 * unit)),
                Text(
                  occasion.date,
                  style: style.sans(12.5 * unit, color: style.faint),
                ),
              ],
            ),
          ),
          SizedBox(width: 12 * unit),
          Text(occasion.when, style: style.sans(14 * unit, color: style.soft)),
        ],
      ),
    ),
  );
}
