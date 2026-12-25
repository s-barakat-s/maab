import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/core/time/hijri_date.dart';

import '../../domain/calendar_days.dart';
import '../../domain/calendar_words.dart';
import '../calendar_style.dart';

/// Asks for a Hijri date and shows the Gregorian day it falls on.
/// Returns the counted day, or null.
Future<int?> showCalendarDateSheet(
  BuildContext context, {
  required HijriDate initial,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  backgroundColor: CalendarStyle.of(context).sheet,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
  ),
  constraints: const BoxConstraints(maxWidth: CalendarLayout.maxWidth),
  builder: (context) => _DateSheet(initial: initial),
);

class _DateSheet extends StatefulWidget {
  const _DateSheet({required this.initial});

  final HijriDate initial;

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  late int _year = widget.initial.year;
  late int _month = widget.initial.month;
  late int _day = widget.initial.day;

  late final _days = FixedExtentScrollController(initialItem: _day - 1);
  late final _months = FixedExtentScrollController(initialItem: _month - 1);
  late final _years = FixedExtentScrollController(
    initialItem: _year - CalendarDays.firstYear,
  );

  @override
  void dispose() {
    _days.dispose();
    _months.dispose();
    _years.dispose();
    super.dispose();
  }

  int get _length => HijriDate.getDaysInMonth(_year, _month);

  int get _chosen =>
      CalendarDays.ofHijri(HijriDate(year: _year, month: _month, day: _day));

  /// A month of 29 days takes the 30th back by one.
  void _fit() {
    if (_day > _length) _day = _length;
  }

  @override
  Widget build(BuildContext context) {
    final style = CalendarStyle.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الذهاب إلى تاريخ',
              textAlign: TextAlign.center,
              style: style.serif(22),
            ),
            const SizedBox(height: 4),
            Text(
              CalendarWords.gregorianFull(_chosen),
              textAlign: TextAlign.center,
              style: style.sans(14.5, color: style.soft),
            ),
            const SizedBox(height: 14),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: SizedBox(
                height: 200,
                child: Row(
                  children: [
                    _wheel(style, _days, [
                      for (var d = 1; d <= _length; d++) '$d',
                    ], (i) => _day = i + 1),
                    _wheel(
                      style,
                      _months,
                      HijriDate.monthNames,
                      (i) => _month = i + 1,
                      flex: 2,
                    ),
                    _wheel(style, _years, [
                      for (
                        var y = CalendarDays.firstYear;
                        y <= CalendarDays.lastYear;
                        y++
                      )
                        '$y',
                    ], (i) => _year = i + CalendarDays.firstYear),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            _ShowButton(
              style: style,
              onTap: () => Navigator.of(context).pop(_chosen),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wheel(
    CalendarStyle style,
    FixedExtentScrollController controller,
    List<String> items,
    ValueChanged<int> onChanged, {
    int flex = 1,
  }) {
    final names = identical(items, HijriDate.monthNames);
    return Expanded(
      flex: flex,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: 42,
        squeeze: 1.1,
        diameterRatio: 1.5,
        selectionOverlay: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(horizontal: BorderSide(color: style.line)),
          ),
        ),
        onSelectedItemChanged: (i) => setState(() {
          onChanged(i);
          _fit();
        }),
        children: [
          for (final item in items)
            Center(
              child: Text(
                item,
                maxLines: 1,
                style: names ? style.sans(17, bold: true) : style.number(19),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShowButton extends StatelessWidget {
  const _ShowButton({required this.style, required this.onTap});

  final CalendarStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(27),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: style.selected,
      ),
      boxShadow: style.selectedShadow,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(27),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Text(
            'اعرض',
            textAlign: TextAlign.center,
            style: style.sans(16, bold: true, color: style.onSelected),
          ),
        ),
      ),
    ),
  );
}
