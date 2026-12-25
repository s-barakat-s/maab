import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/models/prayer_header_data.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';
import 'package:tasbeh/features/home/presentation/widgets/prayer_header/weekday_assets.dart';

/// The day in calligraphy, its Hijri date and the settings button.
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({
    required this.weekday,
    required this.hijriDate,
    required this.onSettingsTap,
    super.key,
  });

  final AppWeekday weekday;
  final String hijriDate;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return Row(
      textDirection: TextDirection.rtl,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            textDirection: TextDirection.ltr,
            children: [
              Image.asset(
                WeekdayAssets.pathFor(weekday),
                width: 100,
                height: 49,
                fit: BoxFit.contain,
                alignment: Alignment.centerRight,
                color: style.text,
                filterQuality: FilterQuality.medium,
                semanticLabel: WeekdayAssets.labelFor(weekday),
              ),
              const SizedBox(height: 6),
              Text(
                hijriDate,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                style: style.sans(14, color: style.text),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: onSettingsTap,
          tooltip: 'الإعدادات',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 46, height: 46),
          style: IconButton.styleFrom(
            backgroundColor: style.fill,
            shape: const CircleBorder(),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          icon: Icon(Icons.settings_outlined, size: 23, color: style.text),
        ),
      ],
    );
  }
}
