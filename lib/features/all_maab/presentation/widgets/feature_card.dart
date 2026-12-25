import 'package:flutter/material.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_style.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/pressable.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

/// One feature: its icon, its name and one short fact about it.
class FeatureCard extends StatelessWidget {
  const FeatureCard({
    required this.item,
    required this.onTap,
    this.fact,
    this.onLongPress,
    super.key,
  });

  final HomeFeatureItem item;
  final String? fact;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  static const _statisticsIcon = 'assets/icons/svg/all_maab_statistics.svg';

  String get _name => switch (item.feature) {
    HomeFeature.prayerTimes => 'المواقيت',
    HomeFeature.calendar => 'التقويم',
    _ => item.label,
  };

  @override
  Widget build(BuildContext context) {
    final style = AllMaabStyle.of(context);
    final icon =
        item.icon ??
        (item.feature == HomeFeature.tasbeehStatistics
            ? _statisticsIcon
            : null);
    final fact = this.fact;
    return Pressable(
      label: fact == null ? _name : '$_name، $fact',
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 106),
        padding: const EdgeInsetsDirectional.fromSTEB(18, 16, 16, 10),
        decoration: BoxDecoration(
          color: style.card,
          borderRadius: const BorderRadius.all(Radius.circular(30)),
          border: Border.all(color: style.cardLine),
          boxShadow: style.cardShadow,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null)
                  RafiqiSvgIcon(icon, size: 25, color: style.accent)
                else
                  Icon(item.fallbackIcon, size: 25, color: style.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fact ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AllMaabStyle.sans(12.5, style.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_name, style: AllMaabStyle.serif(21, style.text)),
            ),
          ],
        ),
      ),
    );
  }
}
