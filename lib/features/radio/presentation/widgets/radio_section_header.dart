import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Editorial section header: display type with a short brass rule above
/// it, like a magazine folio heading.
class RadioSectionHeader extends StatelessWidget {
  const RadioSectionHeader({
    required this.title,
    this.subtitle,
    this.onShowAll,
    super.key,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 2.4,
                decoration: BoxDecoration(
                  color: tokens.brass,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                title,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 24,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              if (subtitle case final value?) ...[
                const SizedBox(height: 3),
                Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.textSecondary),
                ),
              ],
            ],
          ),
        ),
        if (onShowAll != null)
          TextButton(
            onPressed: onShowAll,
            child: Text(
              'عرض الكل',
              style: TextStyle(
                fontFamily: AppFonts.ui,
                color: tokens.outsideCabinet,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}
