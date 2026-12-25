import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/models/prayer_header_data.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// The five prayers; the marker glides to the current one when it changes.
class HomePrayerTimes extends StatelessWidget {
  const HomePrayerTimes({required this.times, required this.onTap, super.key});

  final List<PrayerTimeData> times;
  final VoidCallback onTap;

  static const _move = Duration(milliseconds: 700);

  @override
  Widget build(BuildContext context) {
    if (times.isEmpty) return const SizedBox.shrink();
    final style = HomeStyle.of(context);
    final current = times.indexWhere((time) => time.isCurrent);
    final last = times.length - 1;
    return Semantics(
      button: true,
      label: 'مواقيت الصلاة',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: SizedBox(
            height: 68,
            child: Stack(
              children: [
                if (current >= 0)
                  AnimatedAlign(
                    duration: _move,
                    curve: Curves.easeInOutCubic,
                    alignment: AlignmentDirectional(
                      last == 0 ? 0 : 2 * current / last - 1,
                      0,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 1 / times.length,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: style.primary,
                          ),
                          boxShadow: style.primaryShadow,
                        ),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    for (final (index, time) in times.indexed)
                      Expanded(
                        child: _Time(time: time, current: index == current),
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

class _Time extends StatelessWidget {
  const _Time({required this.time, required this.current});

  final PrayerTimeData time;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedDefaultTextStyle(
          duration: HomePrayerTimes._move,
          style: style.sans(
            14.5,
            color: current ? style.onPrimary : style.text,
            weight: current ? FontWeight.w700 : FontWeight.w500,
          ),
          child: Text(time.name, maxLines: 1),
        ),
        AnimatedDefaultTextStyle(
          duration: HomePrayerTimes._move,
          style: style.number(
            15,
            color: current ? style.onPrimary : style.soft,
            weight: current ? FontWeight.w600 : FontWeight.w400,
          ),
          child: Text(
            // "05:17" reads as 5:17.
            time.time.replaceFirst(RegExp('^0'), ''),
            maxLines: 1,
            textDirection: TextDirection.ltr,
          ),
        ),
      ],
    );
  }
}
