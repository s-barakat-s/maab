import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_lcd_display.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_preset_grid.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_rotary_knob.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_speaker_grille.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_transport_controls.dart';

class VintageRadioPanel extends StatelessWidget {
  const VintageRadioPanel({
    required this.scope,
    required this.onPickPreset,
    required this.onEditPreset,
    required this.onOpenFavorites,
    required this.onToggleFavorite,
    required this.onOpenSleepTimer,
    this.grilleHeight = 104,
    this.showHandle = true,
    super.key,
  });

  final RadioFeatureScope scope;
  final ValueChanged<int> onPickPreset;
  final ValueChanged<int> onEditPreset;
  final VoidCallback onOpenFavorites;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenSleepTimer;
  final double grilleHeight;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    final media = MediaQuery.of(context);
    final fontScale = media.textScaler.scale(1);
    return Semantics(
      container: true,
      label: 'مذياع مآب',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: AspectRatio(
          aspectRatio: 768 / 1008,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              final compact = width < 520;
              final knobSize = (width * .19).clamp(58.0, 110.0).toDouble();
              final sideWidth = knobSize + (compact ? 7 : 12);
              // Match the six physical recesses baked into the 768×1008
              // cabinet asset. Keeping these ratios tied to the source
              // geometry prevents the real keys drifting at other widths.
              final presetColumnGap = width * (12 / 768);
              final presetRowGap = height * (16 / 1008);
              final presetAreaHeight = height * (196 / 1008);
              final presetHeight = (presetAreaHeight - presetRowGap) / 2;
              final dpr = MediaQuery.devicePixelRatioOf(context);
              final cacheWidth = (width * dpr).round().clamp(480, 1536);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: RepaintBoundary(
                          child: Image.asset(
                            RadioMaterialAssets.v5PortraitBaseV3,
                            fit: BoxFit.fill,
                            cacheWidth: cacheWidth,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: width * .04,
                    right: width * .04,
                    top: height * .185,
                    height: height * .17,
                    child: AnimatedBuilder(
                      animation: scope.sleepTimer,
                      builder: (context, _) => RadioSpeakerGrille(
                        tokens: tokens,
                        showFascia: false,
                        onSleepTimer: onOpenSleepTimer,
                        sleepTimerActive: scope.sleepTimer.isActive,
                      ),
                    ),
                  ),
                  Positioned(
                    left: width * .075,
                    right: width * .075,
                    top: height * .385,
                    height: height * .145,
                    child: RepaintBoundary(
                      child: RadioLcdDisplay(
                        scope: scope,
                        tokens: tokens,
                        dense: true,
                        scale: fontScale > 1.3 ? .86 : 1,
                        expand: true,
                        showFrame: false,
                      ),
                    ),
                  ),
                  Positioned(
                    left: width * .055,
                    right: width * .055,
                    top: height * .545,
                    height: height * .19,
                    child: Row(
                      textDirection: TextDirection.ltr,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: sideWidth,
                          child: _KnobColumn(
                            knob: RadioStationKnob(
                              scope: scope,
                              tokens: tokens,
                              onToggleFavorite: onToggleFavorite,
                              size: knobSize,
                            ),
                            label: 'تبديل الإذاعة',
                            tokens: tokens,
                            compact: true,
                            volumeGuidance: false,
                            knobSize: knobSize,
                          ),
                        ),
                        RadioTransportControls(
                          scope: scope,
                          tokens: tokens,
                          compact: compact,
                        ),
                        SizedBox(
                          width: sideWidth,
                          child: _KnobColumn(
                            knob: RadioVolumeKnob(
                              scope: scope,
                              tokens: tokens,
                              size: knobSize,
                            ),
                            label: 'مستوى الصوت',
                            tokens: tokens,
                            compact: true,
                            volumeGuidance: true,
                            knobSize: knobSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: width * (50 / 768),
                    right: width * (50 / 768),
                    top: height * (746 / 1008),
                    height: presetAreaHeight,
                    child: RadioPresetGrid(
                      scope: scope,
                      tokens: tokens,
                      compact: compact,
                      heightOverride: presetHeight,
                      crossAxisSpacing: presetColumnGap,
                      mainAxisSpacing: presetRowGap,
                      hideSecondary: fontScale > 1.6,
                      onPickPreset: onPickPreset,
                      onEditPreset: onEditPreset,
                      onOpenFavorites: onOpenFavorites,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _KnobColumn extends StatelessWidget {
  const _KnobColumn({
    required this.knob,
    required this.label,
    required this.tokens,
    required this.compact,
    required this.volumeGuidance,
    required this.knobSize,
  });

  final Widget knob;
  final String label;
  final RadioVisualTokens tokens;
  final bool compact;
  final bool volumeGuidance;
  final double knobSize;

  @override
  Widget build(BuildContext context) {
    final guidanceHeight = compact ? 15.0 : 18.0;
    final guidanceOverlap = compact ? 8.0 : 7.0;
    return Column(
      children: [
        SizedBox(
          height: guidanceHeight + knobSize - guidanceOverlap,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Positioned(top: guidanceHeight - guidanceOverlap, child: knob),
              RadioKnobGuidance(
                tokens: tokens,
                volume: volumeGuidance,
                width: knobSize * .94,
                height: guidanceHeight,
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppFonts.ui,
            color: tokens.ivoryKey,
            fontSize: compact ? 9.5 : 11.5,
            height: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
