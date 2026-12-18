import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_library_components.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';

/// Real successful-playback history, newest first, capped by the store at
/// its persisted maximum. Clearing history never stops active playback and
/// never removes favorites, presets, or collections.
class RadioRecentScreen extends StatelessWidget {
  const RadioRecentScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  Future<void> _clearHistory(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح سجل الاستماع'),
          content: const Text(
            'سيتم مسح سجل آخر استماع ومحطتك الأخيرة. '
            'لن تتأثر مفضلاتك أو محطاتك المثبتة أو مجموعاتك.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('مسح'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await scope.repository.clearHistory();
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(const SnackBar(content: Text('تعذر مسح سجل الاستماع')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope.repository,
    builder: (context, _) {
      final repository = scope.repository;
      final ids = repository.recentStationIds;
      final stations = repository.recentStations;
      return RadioScreenShell(
        title: 'آخر استماع',
        subtitle: ids.isEmpty ? 'لا يوجد سجل بعد' : '${ids.length} إذاعة',
        actions: [
          IconButton(
            key: const ValueKey('radio-history-clear'),
            tooltip: 'مسح سجل الاستماع',
            onPressed: ids.isEmpty
                ? null
                : () => unawaited(_clearHistory(context)),
            icon: const Icon(Icons.delete_sweep_rounded),
          ),
        ],
        body: ids.isEmpty
            ? const RadioLibraryEmptyState(
                icon: Icons.history_rounded,
                category: RadioCategory.seasonal,
                title: 'لا يوجد سجل استماع حتى الآن',
                body: 'إذاعاتك التي تستمع إليها ستظهر هنا لتعود إليها بضغطة واحدة.',
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
                itemCount: ids.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final tokens = RadioVisualTokens.of(context);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'أحدث ما استمعت إليه أولًا',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: context.appColors.textSecondary,
                                  ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => unawaited(_clearHistory(context)),
                            icon: const Icon(
                              Icons.delete_sweep_outlined,
                              size: 17,
                            ),
                            label: const Text('مسح السجل'),
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.outsideCabinet,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final id = ids[index - 1];
                  final station = repository.stationById(id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: station == null
                        ? const _UnavailableHistoryRow()
                        : RadioStationTile(
                            scope: scope,
                            station: station,
                            tuningScope: stations,
                            scopeLabel: 'آخر استماع',
                            onAddToCollection: () => unawaited(
                              showRadioAddToCollectionSheet(
                                context: context,
                                scope: scope,
                                station: station,
                              ),
                            ),
                          ),
                  );
                },
              ),
      );
    },
  );
}

/// A saved history reference whose station is currently unavailable; the
/// reference stays intact and simply cannot play.
class _UnavailableHistoryRow extends StatelessWidget {
  const _UnavailableHistoryRow();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      enabled: false,
      label: 'إذاعة غير متاحة حاليًا',
      child: Material(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outline.withValues(alpha: .54)),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 13,
            vertical: 14,
          ),
          child: Row(
            children: [
              Icon(
                Icons.radio_button_off_rounded,
                size: 22,
                color: colors.textSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'إذاعة غير متاحة حاليًا',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
