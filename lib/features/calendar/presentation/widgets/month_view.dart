import 'package:flutter/widgets.dart';
import 'package:tasbeh/core/time/hijri_date.dart';

import '../../domain/calendar_days.dart';
import '../../domain/calendar_words.dart';
import '../../domain/hijri_occasions.dart';
import '../calendar_controller.dart';
import '../calendar_style.dart';
import 'occasion_list.dart';

/// ليل الشهر: the month under a horizon of moonlight.
class MonthView extends StatefulWidget {
  const MonthView({
    super.key,
    required this.controller,
    required this.scroll,
    required this.occasions,
    required this.today,
    required this.style,
    required this.unit,
    required this.bottom,
  });

  final CalendarController controller;
  final ScrollController scroll;
  final List<HijriOccasion> occasions;
  final int today;
  final CalendarStyle style;
  final double unit, bottom;

  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView>
    with SingleTickerProviderStateMixin {
  CalendarController get c => widget.controller;
  double get u => widget.unit;

  late final _pages = PageController(initialPage: _chosenMonth);

  /// Hides the change when the month jumps far.
  late final _veil = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 140),
  );

  /// The month the page is being turned to by the code, not by a finger.
  int? _turningTo;

  int get _chosenMonth => CalendarDays.monthOf(c.date);

  @override
  void initState() {
    super.initState();
    c.selected.addListener(_follow);
  }

  @override
  void dispose() {
    c.selected.removeListener(_follow);
    _pages.dispose();
    _veil.dispose();
    super.dispose();
  }

  /// Keeps the open month the one of the chosen day.
  Future<void> _follow() async {
    if (!_pages.hasClients) return;
    final month = _chosenMonth;
    if (month == (_turningTo ?? _pages.page!.round())) return;
    final hidden = c.view.value == 0;
    if (hidden || c.reduceMotion) {
      _turningTo = month;
      _pages.jumpToPage(month);
      _turningTo = null;
      return;
    }
    _turningTo = month;
    if ((month - _pages.page!).abs() < 1.5) {
      await _pages.animateToPage(
        month,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOutCubic,
      );
    } else {
      await _veil.reverse();
      if (!mounted || _turningTo != month) return;
      _pages.jumpToPage(month);
      _veil.forward();
    }
    if (mounted && _turningTo == month) _turningTo = null;
  }

  /// A finger turned the page: the moon goes to that month too.
  void _onPage(int month) {
    if (_turningTo != null || month == _chosenMonth) return;
    final today = CalendarDays.hijri(widget.today);
    c.show(
      month == CalendarDays.monthOf(today)
          ? widget.today
          : CalendarDays.ofHijri(CalendarDays.monthStart(month)),
    );
  }

  void _turnBy(int months) {
    final month = _chosenMonth + months;
    if (month < 0 || month >= CalendarDays.monthCount) return;
    _pages.animateToPage(
      month,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
    );
  }

  void _tapDay(int day) {
    if (day == c.selected.value) {
      c.openNight();
    } else {
      c.show(day);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: widget.scroll,
    physics: const ClampingScrollPhysics(),
    padding: EdgeInsets.only(bottom: widget.bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (d) {
            final v = d.velocity.pixelsPerSecond.dx;
            if (v.abs() > 120) _turnBy(v > 0 ? 1 : -1);
          },
          child: Column(
            children: [
              SizedBox(
                height: 276 * u,
                child: Align(
                  alignment: const Alignment(0, .08),
                  child: ValueListenableBuilder(
                    valueListenable: c.selected,
                    builder: (context, day, _) => Semantics(
                      button: true,
                      label: 'قمر ${c.date.day} ${c.date.monthName}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: c.openNight,
                        child: SizedBox.square(dimension: 124 * u),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: Listenable.merge([_pages, _veil]),
                builder: (context, _) => _title(),
              ),
            ],
          ),
        ),
        SizedBox(height: 12 * u),
        FadeTransition(
          opacity: _veil,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Column(
              children: [
                _letters(),
                SizedBox(height: 3 * u),
                SizedBox(
                  height: 6 * CalendarLayout.monthRow * u,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: CalendarDays.monthCount,
                    onPageChanged: _onPage,
                    itemBuilder: (context, month) => Center(
                      child: SizedBox(
                        width: _gridWidth,
                        child: _MonthGrid(
                          month: month,
                          today: widget.today,
                          selected: c.selected,
                          style: widget.style,
                          unit: u,
                          onTap: _tapDay,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 8 * u),
        Center(
          child: SizedBox(
            width: CalendarLayout.width * u,
            child: OccasionList(
              occasions: widget.occasions,
              style: widget.style,
              unit: u,
            ),
          ),
        ),
      ],
    ),
  );

  double get _gridWidth => 7 * 48.7 * u;

  /// The name leaves with its page and the next one comes with its own.
  Widget _title() {
    final page = _pages.hasClients && _pages.position.hasContentDimensions
        ? _pages.page!
        : _pages.initialPage.toDouble();
    final month = page.round();
    final near = (1 - 2 * (page - month).abs()).clamp(0.0, 1.0);
    final opacity = near * near * (3 - 2 * near) * _veil.value;
    final start = CalendarDays.monthStart(month);
    final style = widget.style;
    Color fade(Color color) => color.withValues(alpha: color.a * opacity);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Column(
        children: [
          Text(
            start.monthName,
            style: style.serif(42 * u, color: fade(style.ink)),
          ),
          Text(
            '${start.year}  ·  ${CalendarWords.gregorianMonths(month)}',
            style: style.sans(14 * u, color: fade(style.faint)),
          ),
        ],
      ),
    );
  }

  Widget _letters() => ExcludeSemantics(
    child: SizedBox(
      width: _gridWidth,
      child: Row(
        children: [
          for (final letter in HijriDate.shortWeekdayNames)
            Expanded(
              child: Text(
                letter,
                textAlign: TextAlign.center,
                style: widget.style.sans(12.5 * u, color: widget.style.faint),
              ),
            ),
        ],
      ),
    ),
  );
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.selected,
    required this.style,
    required this.unit,
    required this.onTap,
  });

  final int month, today;
  final ValueNotifier<int> selected;
  final CalendarStyle style;
  final double unit;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final start = CalendarDays.monthStart(month);
    final first = CalendarDays.ofHijri(start);
    final length = HijriDate.getDaysInMonth(start.year, start.month);
    // Saturday is the first column.
    final offset = (CalendarDays.gregorian(first).weekday + 1) % 7;
    return ValueListenableBuilder(
      valueListenable: selected,
      builder: (context, chosen, _) => Column(
        children: [
          for (var row = 0; row < 6; row++)
            SizedBox(
              height: CalendarLayout.monthRow * unit,
              child: Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: switch (row * 7 + column - offset) {
                        final i when i < 0 || i >= length =>
                          const SizedBox.shrink(),
                        final i => _DayCell(
                          day: first + i,
                          hijriDay: i + 1,
                          monthName: start.monthName,
                          chosen: first + i == chosen,
                          today: first + i == today,
                          style: style,
                          unit: unit,
                          onTap: onTap,
                        ),
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.hijriDay,
    required this.monthName,
    required this.chosen,
    required this.today,
    required this.style,
    required this.unit,
    required this.onTap,
  });

  final int day, hijriDay;
  final String monthName;
  final bool chosen, today;
  final CalendarStyle style;
  final double unit;
  final ValueChanged<int> onTap;

  static const _fade = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final color = chosen ? style.onSelected : style.text;
    return Semantics(
      button: true,
      selected: chosen,
      label: '$hijriDay $monthName، ${CalendarWords.gregorian(day)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(day),
        child: Center(
          child: SizedBox.square(
            dimension: 46 * unit,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.expand,
              children: [
                if (HijriOccasions.isWhiteDay(hijriDay))
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: style.ring, width: 1.3 * unit),
                    ),
                  ),
                AnimatedOpacity(
                  opacity: chosen ? 1 : 0,
                  duration: _fade,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: style.selected,
                      ),
                      boxShadow: style.selectedShadow,
                    ),
                  ),
                ),
                if (today && !chosen)
                  Align(
                    alignment: const Alignment(0, .94),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: style.text,
                      ),
                      child: SizedBox.square(dimension: 4 * unit),
                    ),
                  ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: _fade,
                      style: style.number(
                        17 * unit,
                        weight: chosen || today
                            ? FontWeight.w600
                            : FontWeight.w500,
                        height: 1.05,
                        color: color,
                      ),
                      child: Text('$hijriDay'),
                    ),
                    AnimatedDefaultTextStyle(
                      duration: _fade,
                      style: style.number(
                        9.5 * unit,
                        color: color.withValues(alpha: chosen ? .8 : .62),
                      ),
                      child: Text('${CalendarDays.gregorian(day).day}'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
