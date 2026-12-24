import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_category_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_reciter_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_search_screen.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_card.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_reciter_card.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_search_bar.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_section_header.dart';
import '../radio_presentation_utils.dart';

/// R10-A editorial discovery: a curated library front page. A wide
/// "all stations" cover, the leading category as a featured cover, the
/// remaining categories as distinct procedural covers, then reciters.
class RadioExploreScreen extends StatelessWidget {
  const RadioExploreScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(radioFadeRoute(screen));
  }

  @override
  Widget build(BuildContext context) {
    final repository = scope.repository;
    final categories = RadioCategory.values
        .where((category) {
          if (category == RadioCategory.unclassified) return false;
          return (repository.categoryCounts[category] ?? 0) > 0;
        })
        .toList(growable: false);
    final featured = categories.isEmpty ? null : categories.first;
    final rest = categories.skip(1).toList(growable: false);
    final reciterGroups = repository.stationsByReciterCode.entries
        .take(8)
        .toList(growable: false);
    final tokens = RadioVisualTokens.of(context);
    return RadioScreenShell(
      title: 'استكشف الإذاعات',
      subtitle: '${repository.eligibleStationCount} إذاعة متاحة',
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            sliver: SliverToBoxAdapter(
              child: RadioSearchBar(
                onTap: () => _push(context, RadioSearchScreen(scope: scope)),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
            sliver: SliverToBoxAdapter(
              child: SizedBox(
                height: 150,
                child: _AllStationsCover(
                  count: repository.eligibleStationCount,
                  tokens: tokens,
                  onTap: () => _push(context, RadioSearchScreen(scope: scope)),
                ),
              ),
            ),
          ),
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
            sliver: SliverToBoxAdapter(
              child: RadioSectionHeader(
                title: 'الأقسام',
                subtitle: 'مكتبة مصنفة بعناية، لكل قسم طابعه',
              ),
            ),
          ),
          if (featured != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: 158,
                  child: RadioCategoryCard(
                    category: featured,
                    count: repository.categoryCounts[featured] ?? 0,
                    featured: true,
                    onTap: () => _push(
                      context,
                      RadioCategoryScreen(scope: scope, category: featured),
                    ),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent:
                    158 +
                    (MediaQuery.textScalerOf(context).scale(20) - 20).clamp(
                          0.0,
                          20.0,
                        ) *
                        1.6,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final category = rest[index];
                return RadioCategoryCard(
                  category: category,
                  count: repository.categoryCounts[category] ?? 0,
                  onTap: () => _push(
                    context,
                    RadioCategoryScreen(scope: scope, category: category),
                  ),
                );
              }, childCount: rest.length),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            sliver: SliverToBoxAdapter(
              child: RadioSectionHeader(
                title: 'اكتشف القراء',
                subtitle: 'أصوات موثقة برواياتها',
                onShowAll: () => _push(
                  context,
                  RadioCategoryScreen(
                    scope: scope,
                    category: RadioCategory.reciters,
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final entry = reciterGroups[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RadioReciterCard(
                    reciterName:
                        entry.value.first.reciterName ??
                        radioStationDisplayName(entry.value.first),
                    stations: entry.value,
                    onTap: () => _push(
                      context,
                      RadioReciterScreen(scope: scope, reciterCode: entry.key),
                    ),
                  ),
                );
              }, childCount: reciterGroups.length),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wide editorial cover for the full catalog, reusing the reciters
/// artwork family in deep Maab green.
class _AllStationsCover extends StatelessWidget {
  const _AllStationsCover({
    required this.count,
    required this.tokens,
    required this.onTap,
  });

  final int count;
  final RadioVisualTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'كل الإذاعات، $count إذاعة في الفهرس المحلي',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: tokens.cabinetBottom,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: RadioCategoryArtwork(
            category: RadioCategory.officialBroadcasters,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'مكتبة مَآب الإذاعية',
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: tokens.brassHighlight,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'كل الإذاعات',
                          style: TextStyle(
                            fontFamily: AppFonts.primary,
                            color: Color(0xFFF6F1E0),
                            fontSize: 30,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$count إذاعة في الفهرس المحلي',
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: const Color(
                              0xFFF6F1E0,
                            ).withValues(alpha: .82),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tokens.brassHighlight.withValues(alpha: .7),
                      ),
                      color: const Color(0x26000000),
                    ),
                    child: Icon(
                      Icons.arrow_back_rounded,
                      color: tokens.brassHighlight,
                      size: 20,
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
