import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_preset_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_driving_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_explore_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_favorites_screen.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_sleep_timer_sheet.dart';
import 'package:tasbeh/features/radio/presentation/widgets/vintage_radio_panel.dart';

/// Radio-specific expanded player hosted by the shared full-player sheet.
///
/// Renders the same vintage cabinet as the embedded Home panel — one
/// physical device, not a second interface. Opening never claims audio
/// ownership or starts playback; every command flows through the shared
/// feature scope and media controller, and station switching uses the
/// single authoritative tuning scope.
class RadioFullPlayerView extends StatelessWidget {
  const RadioFullPlayerView({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final RadioMediaController controller;
  final VoidCallback onClose;

  void _openStationList(BuildContext context, RadioFeatureScope scope) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        builder: (sheetContext) {
          final stations = scope.tuningStations;
          final selectedId = scope.selectedStation?.stationId;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: .66,
            minChildSize: .42,
            maxChildSize: .92,
            builder: (context, scrollController) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الإذاعات · ${scope.tuningLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${stations.length} إذاعة',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: context.appColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: stations.isEmpty
                      ? Center(
                          child: Text(
                            'لا توجد إذاعات في هذا النطاق',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: context.appColors.textSecondary,
                                ),
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                          itemCount: stations.length,
                          itemBuilder: (context, index) {
                            final station = stations[index];
                            final selected = station.stationId == selectedId;
                            return ListTile(
                              minTileHeight: 56,
                              leading: Icon(
                                selected
                                    ? Icons.graphic_eq_rounded
                                    : Icons.radio_rounded,
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              title: Text(
                                radioStationDisplayName(station),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                unawaited(scope.commitTuningStation(station));
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openVolumeSheet(BuildContext context, RadioFeatureScope scope) {
    var liveValue = scope.settings.volume;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (sheetContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: StatefulBuilder(
              builder: (sheetContext, setSheetState) => Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'مستوى صوت الإذاعة',
                      style: Theme.of(sheetContext).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'يُطبَّق على بث الإذاعة فقط، ويُعاد مستوى الصوت الأصلي '
                      'عند تشغيل ميزات أخرى. لا يغيّر مستوى صوت الجهاز.',
                      style: Theme.of(sheetContext).textTheme.bodySmall
                          ?.copyWith(
                            color: Theme.of(
                              sheetContext,
                            ).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    Slider(
                      value: liveValue.clamp(0.0, 1.0),
                      divisions: 20,
                      label: '${(liveValue * 100).round()}%',
                      onChanged: (value) {
                        liveValue = value;
                        setSheetState(() {});
                      },
                      onChangeEnd: (value) => unawaited(
                        scope.updateSettings(
                          scope.settings.copyWith(volume: value),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = RadioFeatureScope.instance;
    final colors = context.appColors;
    return AnimatedBuilder(
      animation: Listenable.merge([scope, scope.sleepTimer]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('radio-full-player-close'),
                tooltip: 'تصغير المشغل',
                onPressed: onClose,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'إذاعة مَآب',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'المشغل الكامل',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 8),
          // The very same physical cabinet as the Home panel, with a
          // taller speaker grille suited to the expanded layout.
          VintageRadioPanel(
            scope: scope,
            grilleHeight: 132,
            onPickPreset: (index) => unawaited(
              showRadioPresetPicker(
                context: context,
                scope: scope,
                slotIndex: index,
                onBrowse: () => _openStationList(context, scope),
              ),
            ),
            onEditPreset: (index) => unawaited(
              showRadioPresetEdit(
                context: context,
                scope: scope,
                slotIndex: index,
                onBrowse: () => _openStationList(context, scope),
              ),
            ),
            onOpenFavorites: () {
              Navigator.of(context).push(
                radioFadeRoute(
                  RadioFavoritesScreen(
                    scope: scope,
                    onBrowse: () => Navigator.of(
                      context,
                    ).push(radioFadeRoute(RadioExploreScreen(scope: scope))),
                  ),
                ),
              );
            },
            onToggleFavorite: () {
              final station = scope.selectedStation;
              if (station == null) return;
              scope.requestSelectionHaptic();
              unawaited(scope.repository.toggleFavorite(station.stationId));
            },
            onOpenSleepTimer: () => unawaited(
              showRadioSleepTimerSheet(context: context, scope: scope),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-stations'),
                onPressed: () => _openStationList(context, scope),
                icon: const Icon(Icons.list_rounded),
                label: const Text('قائمة الإذاعات'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-add-collection'),
                onPressed: () {
                  final station = scope.selectedStation;
                  if (station == null) return;
                  unawaited(
                    showRadioAddToCollectionSheet(
                      context: context,
                      scope: scope,
                      station: station,
                    ),
                  );
                },
                icon: const Icon(Icons.playlist_add_rounded),
                label: const Text('إضافة إلى مجموعة'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-stop'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: controller.capabilities.canStop
                    ? () => unawaited(controller.stop())
                    : null,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('إيقاف البث'),
              ),
              // Advanced controls share the same compact action rows so
              // sleep/volume stay fully visible above the sheet edge.

              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-sleep'),
                onPressed: () => unawaited(
                  showRadioSleepTimerSheet(context: context, scope: scope),
                ),
                icon: const Icon(Icons.bedtime_rounded),
                label: Text(
                  scope.sleepTimer.isActive
                      ? radioSleepRemainingLabel(scope.sleepTimer)
                      : 'مؤقت النوم',
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-volume'),
                onPressed: () => _openVolumeSheet(context, scope),
                icon: Icon(
                  scope.settings.volume <= 0
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                ),
                label: Text(
                  'صوت الإذاعة ${(scope.settings.volume * 100).round()}%',
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('radio-full-player-driving'),
                onPressed: () => Navigator.of(
                  context,
                ).push(radioFadeRoute(RadioDrivingScreen(scope: scope))),
                icon: const Icon(Icons.directions_car_rounded),
                label: const Text('وضع القيادة'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              scope.tuningLabel,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
