import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/journey_share_image.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_day_sheet.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_hero.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_month_sheet.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_stations_sheet.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_summary_row.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_week.dart';
import 'package:tasbeh/shared/horizon/horizon_page.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

/// «رحلتي»: the streak rising from the horizon, then the week and the month.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen>
    with WidgetsBindingObserver {
  final _store = DailyWirdRepository.instance;
  var _sharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_refresh);
    _store.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.initialize();
  }

  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final png = await renderJourneyShareImage(
        streak: _store.currentStreak,
        palette: HorizonPalette.of(context),
      );
      await const MethodChannel(
        'maab/share',
      ).invokeMethod<void>('shareAyahImage', {'png': png});
    } on Exception {
      messenger?.showSnackBar(
        const SnackBar(content: Text('تعذرت المشاركة. حاول مرة أخرى.')),
      );
    } finally {
      _sharing = false;
    }
  }

  void _openDay(DateTime date) {
    if (date.isAfter(LocalDay.date(DateTime.now()))) return;
    showHorizonSheet<void>(
      context: context,
      builder: (_) => JourneyDaySheet(date: date, store: _store),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HorizonPalette.of(context);
    if (!_store.initialized) return ColoredBox(color: palette.ground);
    final streak = _store.currentStreak;
    final ready = streak > 0;
    return HorizonPage(
      title: 'رحلتي',
      ink: HorizonTone.emerald.onSky(palette),
      action: ready
          ? HorizonRoundButton(
              glyph: HorizonGlyph.share,
              label: 'مشاركة رحلتي',
              color: HorizonTone.emerald.onSky(palette),
              onTap: _share,
            )
          : null,
      builder: (context, entrance) => Column(
        children: [
          JourneyHero(
            streak: streak,
            longest: _store.longestStreak,
            entrance: entrance,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: HorizonPage.maxWidth),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: HorizonReveal(
                    animation: entrance,
                    from: .46,
                    child: JourneyWeek(
                      store: _store,
                      entrance: entrance,
                      onDayTap: _openDay,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: HorizonReveal(
                    animation: entrance,
                    from: .58,
                    child: _summary(streak),
                  ),
                ),
                SizedBox(height: 28 + MediaQuery.paddingOf(context).bottom),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(int streak) {
    final today = LocalDay.date(DateTime.now());
    final hijri = HijriDate.fromGregorian(today);
    // DateTime's own arithmetic keeps midnight across a clock change.
    final monthStart = DateTime(
      today.year,
      today.month,
      today.day - hijri.day + 1,
    );
    final done = _store.completedBetween(monthStart, today);
    final station = JourneyStation.next(streak);
    return Column(
      children: [
        JourneySummaryRow(
          title: hijri.monthName,
          value: '$done من ${JourneyWords.days(hijri.day)}',
          onTap: () => showHorizonSheet<void>(
            context: context,
            builder: (_) => JourneyMonthSheet(
              store: _store,
              month: hijri,
              start: monthStart,
              onDayTap: _openDay,
            ),
          ),
        ),
        Divider(height: 1, color: HorizonPalette.of(context).line),
        JourneySummaryRow(
          title: station == null ? 'المحطات' : 'المحطة القادمة',
          value: station == null
              ? 'وصلت إليها كلها'
              : '${station.length}، باقي ${JourneyWords.days(station.days - streak)}',
          onTap: () => showHorizonSheet<void>(
            context: context,
            builder: (_) => JourneyStationsSheet(store: _store),
          ),
        ),
      ],
    );
  }
}
