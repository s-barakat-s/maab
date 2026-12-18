import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Editorial reciter row: an arch-shaped monogram medallion carrying the
/// first letter of the reciter's name, display typography, and a hairline
/// brass rule instead of a generic Material card outline.
class RadioReciterCard extends StatelessWidget {
  const RadioReciterCard({
    required this.reciterName,
    required this.stations,
    required this.onTap,
    super.key,
  });

  final String reciterName;
  final List<RadioStation> stations;
  final VoidCallback onTap;

  String get _monogram {
    final name = reciterName.trim();
    if (name.isEmpty) return 'ق';
    // Skip honorifics so the letter is the reciter's own.
    for (final prefix in const ['الشيخ ', 'القارئ ', 'الدكتور ']) {
      if (name.startsWith(prefix) && name.length > prefix.length) {
        return name.substring(prefix.length).characters.first;
      }
    }
    return name.characters.first;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    return Semantics(
      button: true,
      label: '$reciterName، ${stations.length} إذاعة',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceElevated.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tokens.brass.withValues(alpha: .38),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 62,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [tokens.cabinetTop, tokens.cabinetBottom],
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(26),
                      topRight: Radius.circular(26),
                      bottomLeft: Radius.circular(10),
                      bottomRight: Radius.circular(10),
                    ),
                    border: Border.all(
                      color: tokens.brass.withValues(alpha: .65),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _monogram,
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      color: tokens.brassHighlight,
                      fontSize: 26,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reciterName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.thmanyahSans,
                          color: colors.textPrimary,
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 18,
                            height: 1.6,
                            color: tokens.brass,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '${stations.length} رواية وتلاوة',
                            style: TextStyle(
                              fontFamily: AppFonts.ui,
                              color: colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: tokens.brass,
                  size: 17,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
