import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Simplified driving/passenger mode: `وضع القيادة`.
///
/// Large station title and status, large transport and preset controls
/// with 64+ logical-pixel targets, explicit stop, and an exit action.
/// Opening or closing this mode never restarts playback. It is never
/// enabled automatically from location or movement, requests no
/// permissions, adds no wake lock or Android Auto support, and does not
/// claim the interface makes phone interaction safe while driving.
class RadioDrivingScreen extends StatelessWidget {
  const RadioDrivingScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  Future<void> _openFavoritesPicker(BuildContext context) async {
    final repository = scope.repository;
    final favorites = repository.favoriteStations;
    if (favorites.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('لا توجد إذاعات مفضلة بعد.')),
        );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        minChildSize: .4,
        maxChildSize: .88,
        builder: (context, scrollController) => ListView.builder(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          itemCount: favorites.length,
          itemBuilder: (context, index) {
            final station = favorites[index];
            return ListTile(
              minTileHeight: 64,
              leading: const Icon(Icons.radio_rounded),
              title: Text(
                radioStationDisplayName(station),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                unawaited(
                  scope.playStation(
                    station,
                    scope: favorites,
                    scopeLabel: 'المفضلة',
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope,
    builder: (context, _) {
      final tokens = RadioVisualTokens.of(context);
      final colors = context.appColors;
      final station = scope.selectedStation;
      final state = scope.playbackState;
      final statusLabel =
          state.status == RadioPlaybackStatus.idle && station != null
          ? 'جاهز للاستماع'
          : radioPlaybackLabel(state);
      return Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          elevation: 0,
          title: const Text('وضع القيادة', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: 'خروج من وضع القيادة',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close_rounded, size: 28),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Semantics(
                container: true,
                label: [
                  (station == null ? null : radioStationDisplayName(station)) ?? 'اختر إذاعة',
                  if (station != null) radioStationMetadata(station) ?? '',
                  statusLabel,
                ].where((part) => part.isNotEmpty).join('، '),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  decoration: BoxDecoration(
                    color: tokens.lcdSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.brass, width: 1.4),
                  ),
                  child: Column(
                    children: [
                      Text(
                        (station == null ? null : radioStationDisplayName(station)) ?? 'اختر إذاعة',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: tokens.lcdText,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      if (station != null &&
                          radioStationMetadata(station) != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          radioStationMetadata(station)!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: tokens.lcdMuted),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(
                              color: state.status == RadioPlaybackStatus.error
                                  ? tokens.brassHighlight
                                  : tokens.lcdText,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _DrivingButton(
                    icon: Icons.skip_previous_rounded,
                    label: 'السابق',
                    size: 72,
                    onPressed: scope.canSelectPrevious
                        ? () => unawaited(scope.selectPrevious())
                        : null,
                  ),
                  _DrivingPrimaryButton(scope: scope),
                  _DrivingButton(
                    icon: Icons.skip_next_rounded,
                    label: 'التالي',
                    size: 72,
                    onPressed: scope.canSelectNext
                        ? () => unawaited(scope.selectNext())
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Text(
                'المحطات المحفوظة',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              _DrivingPresets(onFavorites: () => _openFavoritesPicker(context)),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(64),
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: () => unawaited(scope.runtime.stopPlayback()),
                      icon: const Icon(Icons.stop_circle_outlined, size: 30),
                      label: const Text(
                        'إيقاف البث',
                        style: TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'استخدم الجهاز فقط عندما تكون متوقفًا بأمان.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DrivingPrimaryButton extends StatelessWidget {
  const _DrivingPrimaryButton({required this.scope});

  final RadioFeatureScope scope;

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    final state = scope.playbackState;
    final busy = switch (state.status) {
      RadioPlaybackStatus.connecting ||
      RadioPlaybackStatus.buffering ||
      RadioPlaybackStatus.reconnecting => true,
      RadioPlaybackStatus.idle ||
      RadioPlaybackStatus.playing ||
      RadioPlaybackStatus.paused ||
      RadioPlaybackStatus.stopped ||
      RadioPlaybackStatus.error => false,
    };
    final playing = state.status == RadioPlaybackStatus.playing;
    final label = busy
        ? 'إلقاء الاتصال'
        : playing
        ? 'إيقاف مؤقت'
        : state.status == RadioPlaybackStatus.error
        ? 'إعادة المحاولة'
        : 'تشغيل';
    return Semantics(
      button: true,
      label: label,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: tokens.brass, width: 2),
          boxShadow: [
            BoxShadow(
              color: tokens.enclosureShadow.withValues(alpha: .35),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: tokens.control,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => unawaited(scope.togglePrimary()),
            child: SizedBox.square(
              dimension: 88,
              child: Center(
                child: busy
                    ? const SizedBox.square(
                        dimension: 30,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 44,
                        color: Colors.white,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrivingButton extends StatelessWidget {
  const _DrivingButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    child: IconButton(
      onPressed: onPressed,
      iconSize: size * .52,
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      style: IconButton.styleFrom(
        backgroundColor: context.appColors.surfaceElevated,
        foregroundColor: context.appColors.primary,
        disabledBackgroundColor: context.appColors.surfaceSoft,
      ),
      icon: Icon(icon),
    ),
  );
}

/// Five named preset stations plus the permanent sixth favorites button,
/// sized for 64-logical-pixel touch targets in driving mode.
class _DrivingPresets extends StatelessWidget {
  const _DrivingPresets({required this.onFavorites});

  final VoidCallback onFavorites;

  @override
  Widget build(BuildContext context) {
    final repository = RadioFeatureScope.instance.repository;
    final tokens = RadioVisualTokens.of(context);
    return AnimatedBuilder(
      animation: repository,
      builder: (context, _) {
        final presetIds = repository.presetStationIds;
        final selectedId = RadioFeatureScope.instance.selectedStation
            ?.stationId;
        return Row(
          children: [
            for (var index = 0; index < 6; index++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 3),
                  child: _DrivingPresetButton(
                    tokens: tokens,
                    // Named presets only: short station/reciter names, never
                    // numeric labels; the sixth is the permanent heart
                    // button.
                    label: _slotLabel(repository, index),
                    isFavorites: index == 5,
                    selected: index < presetIds.length &&
                        presetIds[index] == selectedId,
                    onTap: () {
                      if (index == 5) {
                        onFavorites();
                        return;
                      }
                      final station = index < presetIds.length
                          ? repository.stationById(presetIds[index] ?? '')
                          : null;
                      if (station == null) return;
                      final presetStations = presetIds
                          .whereType<String>()
                          .map(repository.stationById)
                          .whereType<RadioStation>()
                          .toList(growable: false);
                      unawaited(
                        RadioFeatureScope.instance.playStation(
                          station,
                          scope: presetStations,
                          scopeLabel: 'المحطات المحفوظة',
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static String _slotLabel(
    RadioRepository repository,
    int index,
  ) {
    if (index == 5) return 'المفضلة';
    final ids = repository.presetStationIds;
    final id = index < ids.length ? ids[index] : null;
    if (id == null) return 'إضافة';
    final station = repository.stationById(id);
    if (station == null) return 'غير متاحة';
    return radioPresetShortName(station);
  }
}

class _DrivingPresetButton extends StatelessWidget {
  const _DrivingPresetButton({
    required this.tokens,
    required this.label,
    required this.isFavorites,
    required this.selected,
    required this.onTap,
  });

  final RadioVisualTokens tokens;

  /// Short human-readable slot label: reciter/station short name, or
  /// `المفضلة` for the permanent sixth heart slot.
  final String label;
  final bool isFavorites;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: isFavorites ? 'فتح الإذاعات المفضلة' : label,
      child: Material(
        color: selected ? tokens.control : tokens.enclosure,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.brass, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isFavorites)
                    Icon(
                      Icons.favorite_rounded,
                      size: 18,
                      color: selected ? Colors.white : tokens.brass,
                    )
                  else
                    Icon(
                      Icons.push_pin_rounded,
                      size: 15,
                      color: selected ? Colors.white : tokens.brass,
                    ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected ? Colors.white : tokens.lcdText,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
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
