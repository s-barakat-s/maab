import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_preferences_store.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_asset_patch.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';

class RadioPresetGrid extends StatelessWidget {
  const RadioPresetGrid({
    required this.scope,
    required this.tokens,
    required this.onPickPreset,
    required this.onEditPreset,
    required this.onOpenFavorites,
    this.crossAxisCount = 3,
    this.compact = false,
    this.heightOverride,
    this.labelScale = 1,
    this.hideSecondary = false,
    this.crossAxisSpacing,
    this.mainAxisSpacing,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioVisualTokens tokens;
  final ValueChanged<int> onPickPreset;
  final ValueChanged<int> onEditPreset;
  final VoidCallback onOpenFavorites;
  final int crossAxisCount;
  final bool compact;

  /// Landscape-only sizing: explicit key height, larger labels on tablets,
  /// and dropping redundant secondary metadata when text is very large.
  final double? heightOverride;
  final double labelScale;
  final bool hideSecondary;
  final double? crossAxisSpacing;
  final double? mainAxisSpacing;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope,
    builder: (context, _) {
      final repository = scope.repository;
      final ids = repository.presetStationIds;
      final presetStations = ids
          .whereType<String>()
          .map(repository.stationById)
          .whereType<RadioStation>()
          .toList(growable: false);
      final textScale = MediaQuery.textScalerOf(context).scale(1);
      final scaledLabelHeight = MediaQuery.textScalerOf(context).scale(12);
      // At very large text the station name wins; redundant secondary
      // metadata is suppressed instead of clipping (full name stays in
      // semantics).
      final suppressSecondary = hideSecondary || textScale > 1.6;
      final presetHeight =
          heightOverride ??
          (compact ? 48.0 : 52.0) +
              (scaledLabelHeight - 12).clamp(0.0, 24.0).toDouble() * 1.7;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisExtent: presetHeight,
          crossAxisSpacing: crossAxisSpacing ?? (compact ? 5 : 7),
          mainAxisSpacing: mainAxisSpacing ?? (compact ? 5 : 7),
        ),
        itemCount: RadioPreferencesStore.presetSlotCount + 1,
        itemBuilder: (context, index) {
          if (index == RadioPreferencesStore.presetSlotCount) {
            return _PresetKey(
              tokens: tokens,
              label: 'المفضلة',
              fullSemanticLabel: 'فتح الإذاعات المفضلة',
              secondary: null,
              icon: Icons.favorite_rounded,
              selected: false,
              live: false,
              unavailable: false,
              onTap: onOpenFavorites,
              compact: compact,
              labelScale: labelScale,
            );
          }
          final id = index < ids.length ? ids[index] : null;
          final station = id == null ? null : repository.stationById(id);
          final unavailable = id != null && station == null;
          final selected = id != null && id == scope.selectedStation?.stationId;
          final live =
              selected &&
              !scope.isTuningPreview &&
              !scope.isSelectionPending &&
              scope.runtime.selectedStation?.stationId == id &&
              scope.playbackState.status == RadioPlaybackStatus.playing;
          return _PresetKey(
            tokens: tokens,
            label: station == null
                ? unavailable
                      ? 'غير متاحة'
                      : 'إضافة'
                : radioPresetShortName(station),
            fullSemanticLabel:
                (station == null ? null : radioStationDisplayName(station)) ??
                (unavailable
                    ? 'محطة محفوظة غير متاحة، اضغط لتعديلها'
                    : 'محطة محفوظة فارغة، اضغط للإضافة'),
            secondary: suppressSecondary && station != null
                ? null
                : station == null
                ? unavailable
                      ? 'تعديل'
                      : '+'
                : radioStationMetadata(station),
            selected: selected,
            live: live,
            unavailable: unavailable,
            onTap: station == null
                ? () => onPickPreset(index)
                : () => unawaited(
                    scope.playStation(
                      station,
                      scope: presetStations,
                      scopeLabel: 'المحطات المحفوظة',
                    ),
                  ),
            onLongPress: () => onEditPreset(index),
            compact: compact,
            labelScale: labelScale,
          );
        },
      );
    },
  );
}

class _PresetKey extends StatefulWidget {
  const _PresetKey({
    required this.tokens,
    required this.label,
    required this.fullSemanticLabel,
    required this.secondary,
    this.icon,
    required this.selected,
    required this.live,
    required this.unavailable,
    required this.onTap,
    this.onLongPress,
    required this.compact,
    this.labelScale = 1,
  });

  final RadioVisualTokens tokens;
  final String label;
  final String fullSemanticLabel;
  final String? secondary;
  final IconData? icon;
  final bool selected;
  final bool live;
  final bool unavailable;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool compact;
  final double labelScale;

  @override
  State<_PresetKey> createState() => _PresetKeyState();
}

class _PresetKeyState extends State<_PresetKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.selected,
    label: widget.fullSemanticLabel,
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    excludeSemantics: true,
    child: GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onLongPress: widget.onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        transform: Matrix4.translationValues(0, _pressed ? 1.5 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.compact ? 13 : 15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: _pressed ? .30 : .46),
              blurRadius: _pressed ? 1.5 : 4,
              offset: Offset(0, _pressed ? 1 : 3.5),
            ),
            if (widget.selected)
              BoxShadow(
                color: widget.tokens.brassHighlight.withValues(alpha: .30),
                blurRadius: 7,
                spreadRadius: .4,
              ),
          ],
        ),
        child: Opacity(
          opacity: widget.unavailable ? .62 : 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: RadioAssetPatch(
                      asset: widget.selected
                          ? RadioMaterialAssets.v4SelectedKey
                          : RadioMaterialAssets.v4IvoryKey,
                      centerSlice: const Rect.fromLTRB(27, 27, 211, 74),
                      fallback: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.selected
                              ? widget.tokens.selectedKeyBottom
                              : widget.tokens.ivoryKeyMid,
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        widget.compact ? 13 : 15,
                      ),
                      border: Border.all(
                        color: widget.selected
                            ? widget.tokens.brassHighlight
                            : Color.lerp(
                                widget.tokens.brass,
                                widget.tokens.ivoryKey,
                                .38,
                              )!.withValues(alpha: .92),
                        width: widget.selected ? 1.8 : 1.15,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: .22),
                          Colors.transparent,
                          Colors.black.withValues(alpha: .10),
                        ],
                        stops: const [0, .36, 1],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: .22),
                          blurRadius: 1,
                          offset: const Offset(0, 1),
                          blurStyle: BlurStyle.inner,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .22),
                          blurRadius: 2,
                          offset: const Offset(0, -1.5),
                          blurStyle: BlurStyle.inner,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 5 : 7,
                  vertical: (widget.compact ? 4 : 5) * widget.labelScale,
                ),
                child: ClipRect(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.live) ...[
                            // Confirmed-live is distinct from merely selected:
                            // illuminated green dot + equalizer mark.
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: widget.tokens.liveDot,
                                boxShadow: [
                                  BoxShadow(
                                    color: widget.tokens.liveDot.withValues(
                                      alpha: .65,
                                    ),
                                    blurRadius: 5,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 12,
                              color: widget.tokens.selectedKeyText,
                            ),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: Text(
                              widget.label,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.ui,
                                color: widget.selected
                                    ? widget.tokens.selectedKeyText
                                    : widget.tokens.keyLettering,
                                fontSize:
                                    (widget.compact ? 11 : 12.5) *
                                    widget.labelScale,
                                height: 1.08,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (widget.icon case final icon?) ...[
                        const SizedBox(height: 3),
                        Icon(
                          icon,
                          size: (widget.compact ? 15 : 17) * widget.labelScale,
                          color: widget.selected
                              ? widget.tokens.brassHighlight
                              : Color.lerp(
                                  widget.tokens.brass,
                                  widget.tokens.woodFrameDark,
                                  .25,
                                ),
                        ),
                      ],
                      if (widget.secondary case final secondary?) ...[
                        const SizedBox(height: 3),
                        Text(
                          secondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: widget.selected
                                ? widget.tokens.selectedKeyText.withValues(
                                    alpha: .88,
                                  )
                                : widget.tokens.keyMuted,
                            fontSize:
                                (widget.compact ? 8.5 : 9.5) *
                                widget.labelScale,
                            height: 1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
