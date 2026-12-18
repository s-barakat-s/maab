import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/radio_display_mode_controller.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_preset_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_lcd_display.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_preset_grid.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_rotary_knob.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_sleep_timer_sheet.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_speaker_grille.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_transport_controls.dart';

class RadioLandscapeScreen extends StatefulWidget {
  const RadioLandscapeScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  @override
  State<RadioLandscapeScreen> createState() => _RadioLandscapeScreenState();
}

class _LandscapeKnobColumn extends StatelessWidget {
  const _LandscapeKnobColumn({
    required this.tokens,
    required this.label,
    required this.knob,
    required this.guidance,
    required this.knobSize,
    required this.labelScale,
  });

  final RadioVisualTokens tokens;
  final String label;
  final Widget knob;
  final Widget guidance;
  final double knobSize;
  final double labelScale;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final guidanceHeight = constraints.maxHeight * .13;
      final labelHeight = constraints.maxHeight * .16;
      final availableKnob =
          constraints.maxHeight - guidanceHeight - labelHeight - 2;
      final fittedKnob = knobSize.clamp(48.0, availableKnob).toDouble();
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(height: guidanceHeight, child: Center(child: guidance)),
          SizedBox.square(
            dimension: fittedKnob,
            child: FittedBox(child: knob),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: labelHeight,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: tokens.ivoryKey,
                  fontSize: 11 * labelScale,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  shadows: const [
                    Shadow(color: Color(0x66000000), offset: Offset(0, 1)),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _RadioLandscapeScreenState extends State<RadioLandscapeScreen>
    with WidgetsBindingObserver {
  final RadioDisplayModeController _displayMode = RadioDisplayModeController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_displayMode.enter());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_displayMode.setForeground(true));
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        unawaited(_displayMode.setForeground(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_displayMode.exit());
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    final station = widget.scope.selectedStation;
    if (station == null) return;
    widget.scope.requestSelectionHaptic();
    await widget.scope.repository.toggleFavorite(station.stationId);
  }

  void _openSleepTimer() => unawaited(
    showRadioSleepTimerSheet(context: context, scope: widget.scope),
  );

  void _openFavorites() {
    final stations = widget.scope.repository.favoriteStations;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheetContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .82,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'الإذاعات المفضلة',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: stations.isEmpty
                      ? const Center(child: Text('لا توجد إذاعات مفضلة بعد'))
                      : ListView.builder(
                          itemCount: stations.length,
                          itemBuilder: (context, index) {
                            final station = stations[index];
                            return ListTile(
                              leading: const Icon(Icons.favorite_rounded),
                              title: Text(radioStationDisplayName(station)),
                              subtitle: Text(
                                radioStationMetadata(station) ??
                                    widget.scope.tuningLabel,
                              ),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                unawaited(
                                  widget.scope.playStation(
                                    station,
                                    scope: stations,
                                    scopeLabel: 'المفضلة',
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _pickPreset(int index) => unawaited(
    showRadioPresetPicker(
      context: context,
      scope: widget.scope,
      slotIndex: index,
      onBrowse: _openFavorites,
    ),
  );

  void _editPreset(int index) => unawaited(
    showRadioPresetEdit(
      context: context,
      scope: widget.scope,
      slotIndex: index,
      onBrowse: _openFavorites,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Center(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const radioAspect = 1280 / 720;
                final availableAspect =
                    constraints.maxWidth / constraints.maxHeight;
                final radioWidth = availableAspect > radioAspect
                    ? constraints.maxHeight * radioAspect
                    : constraints.maxWidth;
                final radioHeight = radioWidth / radioAspect;
                final compact = radioHeight < 430 || textScale > 1.3;
                final tablet = radioWidth >= 1000 || radioHeight >= 600;
                final knobSize = (radioHeight * .275)
                    .clamp(62.0, 205.0)
                    .toDouble();
                final labelScale = tablet ? 1.3 : 1.0;
                final lcdScale =
                    (tablet ? 1.2 : 1.0) *
                    (textScale > 1.6
                        ? .70
                        : textScale > 1.3
                        ? .82
                        : 1.0);
                final cacheWidth =
                    (radioWidth * media.devicePixelRatio).round().clamp(
                      960,
                      2560,
                    );

                return SizedBox(
                  width: radioWidth,
                  height: radioHeight,
                  child: Semantics(
                    container: true,
                    label: 'راديو مآب',
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        IgnorePointer(
                          child: ExcludeSemantics(
                            child: RepaintBoundary(
                              child: Image.asset(
                                RadioMaterialAssets.v5LandscapeBase,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                                cacheWidth: cacheWidth,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: radioWidth * .025,
                          right: radioWidth * .025,
                          top: radioHeight * .055,
                          height: radioHeight * .235,
                          child: AnimatedBuilder(
                            animation: widget.scope.sleepTimer,
                            builder: (context, _) => RadioSpeakerGrille(
                              tokens: tokens,
                              compact: compact,
                              scale: tablet ? 1.25 : 1,
                              showFascia: false,
                              sleepTimerActive:
                                  widget.scope.sleepTimer.isActive,
                              onSleepTimer: _openSleepTimer,
                              onExit: () => Navigator.maybePop(context),
                            ),
                          ),
                        ),
                        Positioned(
                          left: radioWidth * .265,
                          right: radioWidth * .265,
                          top: radioHeight * .355,
                          height: radioHeight * .245,
                          child: RepaintBoundary(
                            child: RadioLcdDisplay(
                              scope: widget.scope,
                              tokens: tokens,
                              dense: true,
                              scale: lcdScale,
                              expand: true,
                              showFrame: false,
                            ),
                          ),
                        ),
                        Positioned(
                          left: radioWidth * .045,
                          top: radioHeight * .325,
                          width: radioWidth * .19,
                          height: radioHeight * .40,
                          child: _LandscapeKnobColumn(
                            tokens: tokens,
                            label: 'تبديل الإذاعة',
                            knobSize: knobSize,
                            labelScale: labelScale,
                            guidance: RadioKnobGuidance(
                              tokens: tokens,
                              volume: false,
                              width: knobSize * .92,
                              height: radioHeight * .035,
                            ),
                            knob: RadioStationKnob(
                              scope: widget.scope,
                              tokens: tokens,
                              size: knobSize,
                              onToggleFavorite: () =>
                                  unawaited(_toggleFavorite()),
                            ),
                          ),
                        ),
                        Positioned(
                          right: radioWidth * .045,
                          top: radioHeight * .325,
                          width: radioWidth * .19,
                          height: radioHeight * .40,
                          child: _LandscapeKnobColumn(
                            tokens: tokens,
                            label: 'مستوى الصوت',
                            knobSize: knobSize,
                            labelScale: labelScale,
                            guidance: RadioKnobGuidance(
                              tokens: tokens,
                              volume: true,
                              width: knobSize * .92,
                              height: radioHeight * .035,
                            ),
                            knob: RadioVolumeKnob(
                              scope: widget.scope,
                              tokens: tokens,
                              size: knobSize,
                            ),
                          ),
                        ),
                        Positioned(
                          left: radioWidth * .365,
                          right: radioWidth * .365,
                          top: radioHeight * .61,
                          height: radioHeight * .14,
                          child: Center(
                            child: RadioTransportControls(
                              scope: widget.scope,
                              tokens: tokens,
                              compact: compact,
                              scale: tablet ? 1.35 : 1,
                            ),
                          ),
                        ),
                        Positioned(
                          left: radioWidth * .034,
                          right: radioWidth * .034,
                          top: radioHeight * .805,
                          height: radioHeight * .14,
                          child: RadioPresetGrid(
                            scope: widget.scope,
                            tokens: tokens,
                            crossAxisCount: 6,
                            compact: true,
                            heightOverride: radioHeight * .14,
                            labelScale: labelScale,
                            hideSecondary: textScale > 1.3,
                            onPickPreset: _pickPreset,
                            onEditPreset: _editPreset,
                            onOpenFavorites: _openFavorites,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
