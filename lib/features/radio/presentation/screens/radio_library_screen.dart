import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_preset_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_collections_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_favorites_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_recent_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_statistics_screen.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_preset_grid.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_section_header.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';

/// Personal library: favorites, pinned presets, collections, and real
/// listening history, all backed by locally persisted data.
class RadioLibraryScreen extends StatelessWidget {
  const RadioLibraryScreen({
    required this.scope,
    required this.onBrowse,
    super.key,
  });

  final RadioFeatureScope scope;
  final VoidCallback onBrowse;

  void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push(radioFadeRoute(screen));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope.repository,
    builder: (context, _) {
      final repository = scope.repository;
      final favoriteCount = repository.favoriteStationIds.length;
      final assignedPresets = repository.presetStationIds
          .whereType<String>()
          .length;
      final collectionCount = repository.collections.length;
      final recentCount = repository.recentStationIds.length;
      return RadioScreenShell(
        title: 'مكتبتي',
        subtitle: 'مفضلاتك ومحطاتك المثبتة ومجموعاتك',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            RadioSectionHeader(
              title: 'المفضلة',
              onShowAll: () => _push(
                context,
                RadioFavoritesScreen(scope: scope, onBrowse: onBrowse),
              ),
            ),
            const SizedBox(height: 8),
            _LibrarySummaryCard(
              icon: Icons.favorite_rounded,
              category: RadioCategory.duaAdhkar,
              count: favoriteCount,
              title: favoriteCount == 0
                  ? 'لا توجد إذاعات مفضلة بعد'
                  : 'إذاعاتك المفضلة',
              onTap: () => _push(
                context,
                RadioFavoritesScreen(scope: scope, onBrowse: onBrowse),
              ),
            ),
            const SizedBox(height: 24),
            RadioSectionHeader(
              title: 'المحطات المثبتة',
              onShowAll: () => unawaited(
                showRadioPresetManager(
                  context: context,
                  scope: scope,
                  onBrowse: onBrowse,
                ),
              ),
            ),
            const SizedBox(height: 10),
            RadioPresetGrid(
              scope: scope,
              tokens: RadioVisualTokens.of(context),
              onPickPreset: (index) => unawaited(
                showRadioPresetPicker(
                  context: context,
                  scope: scope,
                  slotIndex: index,
                  onBrowse: onBrowse,
                ),
              ),
              onEditPreset: (index) => unawaited(
                showRadioPresetEdit(
                  context: context,
                  scope: scope,
                  slotIndex: index,
                  onBrowse: onBrowse,
                ),
              ),
              onOpenFavorites: () => _push(
                context,
                RadioFavoritesScreen(scope: scope, onBrowse: onBrowse),
              ),
            ),
            if (assignedPresets == 0) ...[
              const SizedBox(height: 6),
              Text(
                'خمسة أزرار قابلة للتخصيص تختار إذاعاتك المفضلة، والسادس يفتح كل المفضلة.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.appColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 24),
            RadioSectionHeader(
              title: 'مجموعاتي',
              onShowAll: () => _push(
                context,
                RadioCollectionsScreen(scope: scope, onBrowse: onBrowse),
              ),
            ),
            const SizedBox(height: 8),
            _LibrarySummaryCard(
              icon: Icons.library_music_rounded,
              category: RadioCategory.seerahStories,
              count: collectionCount,
              countUnit: 'مجموعة',
              title: collectionCount == 0
                  ? 'لا توجد مجموعات بعد'
                  : 'مجموعاتك الخاصة',
              onTap: () => _push(
                context,
                RadioCollectionsScreen(scope: scope, onBrowse: onBrowse),
              ),
            ),
            const SizedBox(height: 24),
            RadioSectionHeader(
              title: 'آخر استماع',
              onShowAll: () => _push(context, RadioRecentScreen(scope: scope)),
            ),
            const SizedBox(height: 8),
            if (recentCount == 0)
              _LibrarySummaryCard(
                icon: Icons.history_rounded,
                category: RadioCategory.seasonal,
                count: 0,
                title: 'لا يوجد سجل استماع حتى الآن',
                onTap: () => _push(
                  context,
                  RadioRecentScreen(scope: scope),
                ),
              )
            else ...[
              for (final station in repository.recentStations.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: RadioStationTile(
                    scope: scope,
                    station: station,
                    tuningScope: repository.recentStations,
                    scopeLabel: 'آخر استماع',
                    onAddToCollection: () => unawaited(
                      showRadioAddToCollectionSheet(
                        context: context,
                        scope: scope,
                        station: station,
                      ),
                    ),
                  ),
                ),
              _LibrarySummaryCard(
                icon: Icons.history_rounded,
                category: RadioCategory.seasonal,
                count: recentCount,
                title: 'عرض سجل الاستماع كاملًا',
                onTap: () => _push(context, RadioRecentScreen(scope: scope)),
              ),
            ],
            const SizedBox(height: 24),
            // Personal data: local listening statistics entry.
            RadioSectionHeader(
              title: 'رحلة الاستماع',
              onShowAll: () => _push(
                context,
                RadioStatisticsScreen(scope: scope),
              ),
            ),
            const SizedBox(height: 8),
            _LibrarySummaryCard(
              icon: Icons.headphones_rounded,
              category: RadioCategory.featuredRecitations,
              count: null,
              title: 'إحصاءات استماعك المحلية',
              onTap: () => _push(
                context,
                RadioStatisticsScreen(scope: scope),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _LibrarySummaryCard extends StatelessWidget {
  const _LibrarySummaryCard({
    required this.icon,
    required this.category,
    required this.count,
    this.countUnit = 'إذاعة',
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final RadioCategory category;
  final int? count;
  final String countUnit;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    return Semantics(
      button: true,
      label: count == null ? title : '$title، $count',
      child: Material(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: tokens.brass.withValues(alpha: .35)),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  height: 76,
                  child: RadioCategoryArtwork(
                    category: category,
                    child: Center(
                      child: Icon(
                        icon,
                        color: tokens.brassHighlight,
                        size: 24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 16,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (count != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            count == 0 ? 'ابدأ بإضافة أول إذاعة' : '$count $countUnit',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_left_rounded,
                  color: tokens.outsideCabinet,
                ),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
