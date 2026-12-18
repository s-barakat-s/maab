import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/data/radio_preferences_store.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

Future<void> showRadioPresetPicker({
  required BuildContext context,
  required RadioFeatureScope scope,
  required int slotIndex,
  required VoidCallback onBrowse,
}) async {
  final repository = scope.repository;
  final favorites = repository.favoriteStations;
  if (favorites.isEmpty) {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.favorite_border_rounded, size: 44),
            const SizedBox(height: 12),
            Text(
              'أضف إذاعة إلى المفضلة أولًا',
              style: Theme.of(
                sheetContext,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'المحطات المحفوظة تختار من إذاعاتك المفضلة فقط.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                Navigator.pop(sheetContext);
                onBrowse();
              },
              child: const Text('استكشف الإذاعات'),
            ),
          ],
        ),
      ),
    );
    return;
  }
  final selected = await showModalBottomSheet<RadioStation>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .64,
      minChildSize: .42,
      maxChildSize: .9,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'اختر محطة محفوظة',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: favorites.length,
              itemBuilder: (context, index) {
                final station = favorites[index];
                return ListTile(
                  minTileHeight: 58,
                  leading: const Icon(Icons.radio_rounded),
                  title: Text(radioStationDisplayName(station)),
                  subtitle: Text(
                    radioStationMetadata(station) ??
                        station.category.arabicLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(sheetContext, station),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
  if (selected != null) {
    await repository.assignPreset(
      slotIndex: slotIndex,
      stationId: selected.stationId,
    );
  }
}

Future<void> showRadioPresetEdit({
  required BuildContext context,
  required RadioFeatureScope scope,
  required int slotIndex,
  required VoidCallback onBrowse,
}) async {
  final id = scope.repository.presetStationIds[slotIndex];
  if (id == null) {
    await showRadioPresetPicker(
      context: context,
      scope: scope,
      slotIndex: slotIndex,
      onBrowse: onBrowse,
    );
    return;
  }
  final action = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.swap_horiz_rounded),
            title: const Text('استبدال المحطة'),
            onTap: () => Navigator.pop(sheetContext, 'replace'),
          ),
          ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.remove_circle_outline_rounded),
            title: const Text('إزالة من الزر المحفوظ'),
            onTap: () => Navigator.pop(sheetContext, 'remove'),
          ),
        ],
      ),
    ),
  );
  if (action == 'remove') {
    await scope.repository.clearPreset(slotIndex);
  } else if (action == 'replace' && context.mounted) {
    await showRadioPresetPicker(
      context: context,
      scope: scope,
      slotIndex: slotIndex,
      onBrowse: onBrowse,
    );
  }
}

Future<void> showRadioPresetManager({
  required BuildContext context,
  required RadioFeatureScope scope,
  required VoidCallback onBrowse,
}) async {
  final slot = await showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .6,
      minChildSize: .42,
      maxChildSize: .88,
      builder: (context, scrollController) => AnimatedBuilder(
        animation: scope.repository,
        builder: (context, _) {
          final repository = scope.repository;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'تعديل المحطات المحفوظة',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 22),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الزر السادس «المفضلة» دائم ولا يمكن تعديله.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 20),
                  itemCount: RadioPreferencesStore.presetSlotCount,
                  itemBuilder: (context, index) {
                    final id = repository.presetStationIds[index];
                    final station = id == null
                        ? null
                        : repository.stationById(id);
                    return ListTile(
                      minTileHeight: 56,
                      leading: Icon(
                        id == null
                            ? Icons.add_rounded
                            : station == null
                            ? Icons.radio_button_off_rounded
                            : Icons.tune_rounded,
                      ),
                      title: Text(
                        (station == null ? null : radioStationDisplayName(station)) ??
                            (id == null ? 'إضافة محطة' : 'محطة غير متاحة'),
                      ),
                      subtitle: id == null
                          ? null
                          : Text(
                              station == null
                                  ? 'المرجع محفوظ والإذاعة غير متاحة حاليًا'
                                  : 'اضغط للاستبدال أو الإزالة',
                            ),
                      onTap: () => Navigator.pop(sheetContext, index),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 40,
                            child: IconButton(
                              tooltip: 'نقل الزر لأعلى',
                              onPressed: index > 0
                                  ? () => unawaited(
                                      repository.reorderPresets(
                                        oldIndex: index,
                                        newIndex: index - 1,
                                      ),
                                    )
                                  : null,
                              iconSize: 18,
                              icon: const Icon(Icons.arrow_upward_rounded),
                            ),
                          ),
                          SizedBox.square(
                            dimension: 40,
                            child: IconButton(
                              tooltip: 'نقل الزر لأسفل',
                              onPressed:
                                  index <
                                      RadioPreferencesStore.presetSlotCount - 1
                                  ? () => unawaited(
                                      repository.reorderPresets(
                                        oldIndex: index,
                                        newIndex: index + 2,
                                      ),
                                    )
                                  : null,
                              iconSize: 18,
                              icon: const Icon(Icons.arrow_downward_rounded),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
  if (slot != null && context.mounted) {
    await showRadioPresetEdit(
      context: context,
      scope: scope,
      slotIndex: slot,
      onBrowse: onBrowse,
    );
  }
}
