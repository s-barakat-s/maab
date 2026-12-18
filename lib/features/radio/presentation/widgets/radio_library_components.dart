import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';

/// R10-B personal-library shared pieces, in the approved R9/R10 language:
/// procedural category covers, arch medallions, brass rules, ivory/green
/// surfaces. No image assets.

/// Deterministic cover art for a personal collection, chosen from the
/// approved category covers so shelves feel curated, not random.
RadioCategory radioCollectionCoverCategory(String seed) {
  const covers = [
    RadioCategory.reciters,
    RadioCategory.seerahStories,
    RadioCategory.tafsirQuranSciences,
    RadioCategory.duaAdhkar,
    RadioCategory.qiraat,
    RadioCategory.sunnahHadith,
    RadioCategory.seasonal,
    RadioCategory.featuredRecitations,
  ];
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return covers[hash % covers.length];
}

/// Intentional empty state: arch medallion over a soft cover wash,
/// editorial title, calm body, optional actions.
class RadioLibraryEmptyState extends StatelessWidget {
  const RadioLibraryEmptyState({
    required this.icon,
    required this.title,
    required this.body,
    this.category = RadioCategory.reciters,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;
  final RadioCategory category;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 108,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(46),
                  topRight: Radius.circular(46),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
                border: Border.all(color: tokens.brass, width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: tokens.enclosureShadow.withValues(alpha: .25),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: RadioCategoryArtwork(
                category: category,
                child: Center(
                  child: Icon(icon, size: 38, color: tokens.brassHighlight),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: 30,
              height: 2.4,
              decoration: BoxDecoration(
                color: tokens.brass,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 23,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
                height: 1.5,
              ),
            ),
            if (primaryLabel != null && onPrimary != null) ...[
              const SizedBox(height: 22),
              FilledButton(
                onPressed: onPrimary,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.control,
                  foregroundColor: tokens.controlForeground,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: tokens.brass),
                  ),
                ),
                child: Text(
                  primaryLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
            if (secondaryLabel != null && onSecondary != null)
              TextButton(
                onPressed: onSecondary,
                child: Text(
                  secondaryLabel!,
                  style: TextStyle(
                    color: tokens.outsideCabinet,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small brass pin chip marking a favorite pinned to a preset key.
class RadioPinnedChip extends StatelessWidget {
  const RadioPinnedChip({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: tokens.cabinetBottom,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.brass.withValues(alpha: .8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.push_pin_rounded,
            size: 12,
            color: tokens.brassHighlight,
          ),
          const SizedBox(width: 4),
          Text(
            'مثبتة في المحطات المحفوظة',
            style: TextStyle(
              fontFamily: AppFonts.ui,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: tokens.lcdText,
            ),
          ),
        ],
      ),
    );
  }
}
