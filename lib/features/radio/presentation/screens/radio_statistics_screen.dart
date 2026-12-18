import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_listening_stats_store.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import '../radio_presentation_utils.dart';

/// `رحلة الاستماع` — local listening-statistics presentation.
///
/// Every number comes from the stored record of confirmed playing time;
/// no fabricated charts, rankings, or counts. Chart bars are lightweight
/// CustomPainter output with accessible semantic values.
class RadioStatisticsScreen extends StatelessWidget {
  const RadioStatisticsScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  static const _maximumRows = 5;

  String _formatDuration(int ms) {
    if (ms <= 0) return '٠';
    final minutes = ms ~/ 60000;
    if (minutes < 60) return '${ArabicNumerals.integer(minutes)} دقيقة';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (rest == 0) return '${ArabicNumerals.integer(hours)} ساعة';
    return '${ArabicNumerals.integer(hours)} ساعة و'
        '${ArabicNumerals.integer(rest)} دقيقة';
  }

  List<({String label, int ms})> _topEntries(Map<String, int> values) {
    final entries = values.entries.toList(growable: false)
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final entry in entries.take(_maximumRows))
        (label: entry.key, ms: entry.value),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final repository = scope.repository;
    return FutureBuilder<void>(
      future: scope.listeningStats.loaded,
      builder: (context, _) => AnimatedBuilder(
        animation: Listenable.merge([scope, scope.listeningStats]),
        builder: (context, _) {
          final record = scope.listeningStats.record;
          if (record.isEmpty) {
            return RadioScreenShell(
              title: 'رحلة الاستماع',
              subtitle: 'إحصاءات محلية لوقت استماعك الفعلي',
              body: _StatisticsEmptyBody(scope: scope),
            );
          }
          final stations = _topEntries(record.stationMs);
          final reciters = _topEntries(record.reciterMs);
          final weekly = _WeeklyBars(record: record);
          final categories = <({RadioCategory category, int ms})>[];
          final byCategory = <RadioCategory, int>{};
          for (final entry in record.stationMs.entries) {
            final station = repository.stationById(entry.key);
            if (station == null) continue;
            byCategory[station.category] =
                (byCategory[station.category] ?? 0) + entry.value;
          }
          final categoryList = byCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          for (final entry in categoryList.take(_maximumRows)) {
            categories.add((category: entry.key, ms: entry.value));
          }
          return RadioScreenShell(
            title: 'رحلة الاستماع',
            subtitle: 'إحصاءات محلية لوقت استماعك الفعلي',
            body: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                _SummaryCard(
                  icon: Icons.headphones_rounded,
                  title: 'إجمالي وقت الاستماع',
                  value: _formatDuration(record.totalMs),
                ),
                const SizedBox(height: 10),
                _SummaryCard(
                  icon: Icons.radio_rounded,
                  title: 'إذاعات مختلفة سمعتها',
                  value: ArabicNumerals.integer(record.stationMs.length),
                ),
                const SizedBox(height: 20),
                Text(
                  'آخر ٧ أيام',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.appColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                weekly,
                const SizedBox(height: 20),
                if (stations.isNotEmpty) ...[
                  Text(
                    'الإذاعات الأكثر استماعًا',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: context.appColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in stations)
                    _StatsRow(
                      leading: const Icon(Icons.radio_rounded),
                      title:
                          radioStationDisplayNameOrNull(repository.stationById(entry.label)) ??
                          'إذاعة غير متاحة',
                      value: _formatDuration(entry.ms),
                    ),
                  const SizedBox(height: 20),
                ],
                if (reciters.isNotEmpty) ...[
                  Text(
                    'القراء الأكثر استماعًا',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: context.appColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in reciters)
                    _StatsRow(
                      leading: const Icon(Icons.record_voice_over_rounded),
                      title: _reciterName(repository, entry.label),
                      value: _formatDuration(entry.ms),
                    ),
                  const SizedBox(height: 20),
                ],
                if (categories.isNotEmpty) ...[
                  Text(
                    'توزيع الأقسام',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: context.appColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in categories)
                    _StatsRow(
                      leading: const Icon(Icons.category_rounded),
                      title: entry.category.arabicLabel,
                      value: _formatDuration(entry.ms),
                    ),
                ],
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    'أوقات تقديرية لمدة التشغيل الفعلية، محفوظة على جهازك فقط.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _reciterName(RadioRepository repository, String reciterCode) {
    for (final station in repository.eligibleStations) {
      if (station.reciterCode == reciterCode) {
        return station.reciterName ?? radioStationDisplayName(station);
      }
    }
    return reciterCode;
  }
}

class _StatisticsEmptyBody extends StatelessWidget {
  const _StatisticsEmptyBody({required this.scope});

  final RadioFeatureScope scope;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.headphones_rounded,
              size: 52,
              color: colors.textSecondary,
            ),
            const SizedBox(height: 14),
            Text(
              'لم تُسجَّل إحصاءات بعد',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ابدأ الاستماع إلى إذاعة مَآب وسيُحسب وقت البث الفعلي '
              'محليًا على جهازك.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: '$title: $value',
      child: Material(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(icon, color: colors.primary, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.leading,
    required this.title,
    required this.value,
  });

  final Widget leading;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: '$title: $value',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: colors.surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  value,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeeklyBars extends StatelessWidget {
  const _WeeklyBars({required this.record});

  final RadioListeningStatsRecord record;

  static const _weekdayLabels = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final days = <({String label, int ms})>[];
    final now = DateTime.now();
    // Last seven local calendar days, oldest first.
    for (var offset = 6; offset >= 0; offset--) {
      final day = DateTime(now.year, now.month, now.day - offset);
      final key =
          '${day.year.toString().padLeft(4, '0')}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';
      days.add((
        label: _weekdayLabels[day.weekday - 1],
        ms: record.dayMs[key] ?? 0,
      ));
    }
    final maxMs = days
        .map((day) => day.ms)
        .reduce((a, b) => a > b ? a : b);
    return Semantics(
      container: true,
      label: 'استماع آخر سبعة أيام: '
          '${days.map((day) => '${day.label} ${day.ms ~/ 60000} دقيقة').join('، ')}',
      child: Material(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: SizedBox(
            height: 120,
            child: CustomPaint(
              size: const Size(double.infinity, 120),
              painter: _WeeklyBarsPainter(
                values: [
                  for (final day in days)
                    maxMs <= 0 ? 0.0 : day.ms / maxMs,
                ],
                barColor: colors.primary.withValues(alpha: .8),
                trackColor: colors.surfaceSoft,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(top: 96),
                        child: Text(
                          day.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.textSecondary),
                        ),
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

class _WeeklyBarsPainter extends CustomPainter {
  const _WeeklyBarsPainter({
    required this.values,
    required this.barColor,
    required this.trackColor,
  });

  final List<double> values;
  final Color barColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const gap = 6.0;
    final barWidth = (size.width - gap * (values.length - 1)) / values.length;
    const chartHeight = 92.0;
    final trackPaint = Paint()..color = trackColor;
    final barPaint = Paint()..color = barColor;
    for (var index = 0; index < values.length; index++) {
      final left = index * (barWidth + gap);
      final rect = Offset(left, 0) & Size(barWidth, chartHeight);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        trackPaint,
      );
      final fillHeight = chartHeight * values[index].clamp(0.02, 1.0);
      if (values[index] <= 0) continue;
      final fill = Offset(left, chartHeight - fillHeight) &
          Size(barWidth, fillHeight);
      canvas.drawRRect(
        RRect.fromRectAndRadius(fill, const Radius.circular(5)),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_WeeklyBarsPainter oldDelegate) =>
      oldDelegate.values.length != values.length;
}
