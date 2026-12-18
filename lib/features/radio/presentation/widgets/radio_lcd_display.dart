import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_asset_patch.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_status_indicator.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_tuning_scale.dart';

class RadioLcdDisplay extends StatelessWidget {
  const RadioLcdDisplay({
    required this.scope,
    required this.tokens,
    this.dense = false,
    this.scale = 1,
    this.expand = false,
    this.showFrame = true,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioVisualTokens tokens;
  final bool dense;

  /// Landscape-only proportional scaling / filling available height.
  final double scale;
  final bool expand;
  final bool showFrame;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scope, scope.sleepTimer]),
    builder: (context, _) {
      final station = scope.selectedStation;
      final state = scope.playbackState;
      final previewing = scope.isTuningPreview;
      final pendingSelection = scope.isSelectionPending;
      final statusLabel =
          state.status == RadioPlaybackStatus.idle && station != null
          ? 'جاهز للاستماع'
          : radioPlaybackLabel(state);
      final metadata = station == null ? null : radioStationMetadata(station);
      final detailLine = metadata == null
          ? scope.tuningLabel
          : '$metadata  •  ${scope.tuningLabel}';
      final stations = scope.tuningStations;
      final index = stations.indexWhere(
        (item) => item.stationId == station?.stationId,
      );
      return Semantics(
        container: true,
        label: [
          (station == null ? null : radioStationDisplayName(station)) ??
              'اختر إذاعة',
          ?metadata,
          scope.tuningLabel,
          statusLabel,
          if (index >= 0) 'المحطة ${index + 1} من ${stations.length}',
          if (scope.sleepTimer.isActive)
            radioSleepRemainingLabel(scope.sleepTimer),
        ].join('، '),
        child: _OptionalLcdFrame(
          showFrame: showFrame,
          tokens: tokens,
          dense: dense,
          scale: scale,
          child: Stack(
            children: [
              // Glass sheen across the dial window.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: .05),
                          Colors.transparent,
                        ],
                        stops: const [0, .45],
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (station == null
                                  ? null
                                  : radioStationDisplayName(station)) ??
                              'اختر إذاعة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            color: tokens.lcdText,
                            fontSize: (dense ? 16 : 19) * scale,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(
                                color: tokens.lcdGlassGlow.withValues(
                                  alpha: .55,
                                ),
                                blurRadius: 7,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (previewing || pendingSelection)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .32),
                            border: Border.all(color: tokens.brassHighlight),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            previewing ? 'معاينة' : 'ضبط',
                            style: TextStyle(
                              fontFamily: AppFonts.ui,
                              color: const Color(0xFFFFF3DA),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      else
                        RadioStatusIndicator(state: state, tokens: tokens),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          detailLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: tokens.lcdMuted,
                            fontSize: 11.5 * scale,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (index >= 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${index + 1}/${stations.length}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: tokens.brassHighlight,
                            fontSize: 10.5 * scale,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (scope.sleepTimer.isActive) ...[
                        const SizedBox(width: 7),
                        Icon(
                          Icons.bedtime_rounded,
                          size: 11 * scale,
                          color: tokens.brassHighlight,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          radioSleepRemainingLabel(scope.sleepTimer),
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            color: tokens.brassHighlight,
                            fontSize: 9.5 * scale,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (expand) const Spacer(),
                  RadioTuningScale(
                    tokens: tokens,
                    stations: stations,
                    selectedStationId: station?.stationId,
                    // The compact phone bezel has a deliberately shallow
                    // glass opening. Keep the physical ruler inside it rather
                    // than allowing the fixed 48 dp dial to overflow below
                    // the glass at 393 logical pixels wide.
                    height: dense
                        ? showFrame
                              ? 38
                              : 32
                        : 48,
                    onPreview: scope.previewStation,
                    onCommit: (value) =>
                        unawaited(scope.commitTuningStation(value)),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _OptionalLcdFrame extends StatelessWidget {
  const _OptionalLcdFrame({
    required this.showFrame,
    required this.tokens,
    required this.dense,
    required this.scale,
    required this.child,
  });

  final bool showFrame;
  final RadioVisualTokens tokens;
  final bool dense;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (showFrame) {
      return _V4LcdFrame(
        tokens: tokens,
        dense: dense,
        scale: scale,
        child: child,
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        9 * scale,
        (dense ? 4 : 7) * scale,
        9 * scale,
        3 * scale,
      ),
      child: child,
    );
  }
}

class _V4LcdFrame extends StatelessWidget {
  const _V4LcdFrame({
    required this.tokens,
    required this.dense,
    required this.scale,
    required this.child,
  });

  final RadioVisualTokens tokens;
  final bool dense;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final frameX = (width * .027).clamp(5.0, 16.0).toDouble();
      final frameTop = (height * .105).clamp(5.0, 15.0).toDouble();
      final frameBottom = (height * .085).clamp(5.0, 13.0).toDouble();
      final contentPadding = EdgeInsets.fromLTRB(
        frameX + 11 * scale,
        frameTop + (dense ? 2 : 7) * scale,
        frameX + 11 * scale,
        frameBottom + (dense ? 0 : 3) * scale,
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .42),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  frameX,
                  frameTop,
                  frameX,
                  frameBottom,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-.12, -.38),
                      radius: 1.35,
                      colors: [
                        tokens.lcdGlassGlow,
                        tokens.lcdSurface,
                        tokens.lcdGlassDeep,
                      ],
                      stops: const [0, .48, 1],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .38),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                        blurStyle: BlurStyle.inner,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(padding: contentPadding, child: child),
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: RadioAssetPatch(
                    asset: RadioMaterialAssets.v4LcdBezel,
                    centerSlice: const Rect.fromLTRB(60, 60, 704, 158),
                    fallback: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(
                          color: tokens.brassHighlight,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
