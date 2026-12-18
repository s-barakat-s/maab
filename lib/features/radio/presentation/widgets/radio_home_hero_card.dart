import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/app/audio/presentation/application_player.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/application/radio_audio_runtime.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_parser.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Prominent Home feature card for Radio: `إذاعة مَآب`.
///
/// Follows the existing Home feature-card conventions (illustrated card,
/// rounded 28 surface, real text widgets). Renders immediately with a safe
/// discovery state; once the Radio feature has actually been used in this
/// process, it shows real station and playback state from the single
/// shared runtime. It never initializes Radio, loads the catalog,
/// registers network callbacks, or starts playback by itself, and tapping
/// the body only opens the Radio tab. The illustration is static
/// procedural artwork isolated from playback-state updates.
class RadioHomeHeroCard extends StatelessWidget {
  const RadioHomeHeroCard({required this.onOpenRadio, super.key});

  /// Selects the existing Radio tab — never pushes a second Radio Home.
  final VoidCallback onOpenRadio;

  @override
  Widget build(BuildContext context) {
    // Bootstrap-safe probe: when Radio has not been used yet in this
    // process, render the static discovery card without constructing the
    // feature runtime, repository, or network policy.
    if (!RadioAudioRuntime.exists) {
      return _RadioHeroBody(
        onOpenRadio: onOpenRadio,
        onPrimaryAction: onOpenRadio,
        title: 'إذاعة مَآب',
        subtitle: 'أصواتٌ تُطمئن القلب',
        ctaLabel: 'استكشف الإذاعات',
        liveBadge: false,
        ctaOpensPlayer: false,
      );
    }
    final runtime = RadioAudioRuntime.instance;
    return AnimatedBuilder(
      animation: RadioFeatureScope.instance,
      builder: (context, _) {
        final ownsAudio = runtime.ownsSharedMediaSession;
        final state = runtime.playbackState;
        final repository = runtime.repository;
        final catalogReady =
            repository.initializationState == RadioInitializationState.complete;
        final currentStation = ownsAudio ? runtime.selectedStation : null;
        final lastStation = catalogReady ? repository.lastStation : null;
        final eligibleLast =
            lastStation != null &&
                RadioCatalogParser.isRuleEligibleStation(lastStation)
            ? lastStation
            : null;
        final station = currentStation ?? (ownsAudio ? null : eligibleLast);
        final status = state.status;

        // Another feature owns audio: never represent it as Radio and
        // never interrupt it; show Radio's own retained state without a
        // live indicator.
        if (ownsAudio && status == RadioPlaybackStatus.playing) {
          return _RadioHeroBody(
            onOpenRadio: onOpenRadio,
            onPrimaryAction: () => unawaited(
              showApplicationFullPlayer(
                context: context,
                controller: ApplicationMediaRuntime.instance.controller,
              ),
            ),
            title:
                (station == null ? null : radioStationDisplayName(station)) ??
                'إذاعة مَآب',
            subtitle: 'بث مباشر',
            ctaLabel: 'فتح المشغل',
            liveBadge: true,
            ctaOpensPlayer: true,
          );
        }
        if (ownsAudio &&
            (status == RadioPlaybackStatus.connecting ||
                status == RadioPlaybackStatus.buffering ||
                status == RadioPlaybackStatus.reconnecting)) {
          return _RadioHeroBody(
            onOpenRadio: onOpenRadio,
            onPrimaryAction: () => unawaited(
              showApplicationFullPlayer(
                context: context,
                controller: ApplicationMediaRuntime.instance.controller,
              ),
            ),
            title:
                (station == null ? null : radioStationDisplayName(station)) ??
                'إذاعة مَآب',
            subtitle: radioPlaybackLabel(state),
            ctaLabel: 'فتح المشغل',
            liveBadge: false,
            ctaOpensPlayer: true,
          );
        }
        if (ownsAudio && status == RadioPlaybackStatus.paused) {
          return _RadioHeroBody(
            onOpenRadio: onOpenRadio,
            onPrimaryAction: () => unawaited(runtime.resumePlayback()),
            title:
                (station == null ? null : radioStationDisplayName(station)) ??
                'إذاعة مَآب',
            subtitle: 'متوقف مؤقتًا',
            ctaLabel: 'متابعة الاستماع',
            liveBadge: false,
            ctaOpensPlayer: false,
          );
        }
        if (ownsAudio && status == RadioPlaybackStatus.error) {
          return _RadioHeroBody(
            onOpenRadio: onOpenRadio,
            onPrimaryAction: () => unawaited(runtime.resumePlayback()),
            title:
                (station == null ? null : radioStationDisplayName(station)) ??
                'إذاعة مَآب',
            subtitle: radioPlaybackLabel(state),
            ctaLabel: 'إعادة المحاولة',
            liveBadge: false,
            ctaOpensPlayer: false,
          );
        }
        // Radio is not the active audio owner: either a previously
        // listened eligible station or the first-use discovery state.
        if (station != null) {
          return _RadioHeroBody(
            onOpenRadio: onOpenRadio,
            onPrimaryAction: () =>
                unawaited(runtime.playStation(station.stationId)),
            title: radioStationDisplayName(station),
            subtitle: 'آخر إذاعة استمعت إليها',
            ctaLabel: 'متابعة الاستماع',
            liveBadge: false,
            ctaOpensPlayer: false,
          );
        }
        return _RadioHeroBody(
          onOpenRadio: onOpenRadio,
          onPrimaryAction: onOpenRadio,
          title: 'إذاعة مَآب',
          subtitle: 'أصواتٌ تُطمئن القلب',
          ctaLabel: 'استكشف الإذاعات',
          liveBadge: false,
          ctaOpensPlayer: false,
        );
      },
    );
  }
}

/// The card's player action routes through the app's single shared
/// overlay; it renders the active owner's presentation and never
/// restarts a stream.
class _RadioHeroBody extends StatelessWidget {
  const _RadioHeroBody({
    required this.onOpenRadio,
    required this.onPrimaryAction,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.liveBadge,
    required this.ctaOpensPlayer,
  });

  final VoidCallback onOpenRadio;
  final VoidCallback onPrimaryAction;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final bool liveBadge;
  final bool ctaOpensPlayer;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final tokens = RadioVisualTokens.of(context);
    return Semantics(
      button: true,
      label: 'إذاعة مَآب: $subtitle',
      child: Material(
        color: colors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: colors.outline.withValues(alpha: .55)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Body tap only opens the Radio tab — never playback.
          onTap: onOpenRadio,
          child: Container(
            // Fixed height: this card lives in Home's unbounded ListView.
            height: 176,
            padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (liveBadge) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.control,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'بث مباشر',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontFamily: AppFonts.thmanyahSans,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: AppFonts.ui,
                          color: colors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.icon(
                          key: ValueKey('radio-home-hero-cta'),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                            minimumSize: const Size.fromHeight(44),
                          ),
                          onPressed: onPrimaryAction,
                          icon: Icon(
                            ctaOpensPlayer
                                ? Icons.headphones_rounded
                                : Icons.radio_rounded,
                            size: 18,
                          ),
                          label: Text(ctaLabel),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Static procedural illustration, isolated from playback
                // state changes behind its own RepaintBoundary.
                RepaintBoundary(
                  child: SizedBox.square(
                    dimension: 138,
                    child: CustomPaint(
                      painter: _RadioHeroIllustration(tokens: tokens),
                      child: const SizedBox.expand(),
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
}

/// Vintage tabletop-radio illustration with a subtle Islamic arch motif
/// behind it: cream/sage enclosure, woven grille hint, brass trim, green
/// LCD strip — matching the approved physical cabinet's
/// design language with the app's RadioVisualTokens.
class _RadioHeroIllustration extends CustomPainter {
  const _RadioHeroIllustration({required this.tokens});

  final RadioVisualTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle pointed Islamic arch motif behind the radio.
    final arch = Path()
      ..moveTo(w * .16, h * .96)
      ..lineTo(w * .16, h * .46)
      ..quadraticBezierTo(w * .16, h * .16, w * .5, h * .1)
      ..quadraticBezierTo(w * .84, h * .16, w * .84, h * .46)
      ..lineTo(w * .84, h * .96)
      ..close();
    final archPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = tokens.brass.withValues(alpha: .5);
    canvas.drawPath(arch, archPaint);

    // Enclosure.
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * .08, h * .42, w * .84, h * .5),
      Radius.circular(w * .1),
    );
    canvas.drawRRect(body, Paint()..color = tokens.enclosure);
    final trim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = tokens.brass;
    canvas.drawRRect(body, trim);

    // Horizontal recessed grille slots.
    final grille = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = tokens.speakerThread.withValues(alpha: .9);
    final grilleRect = Rect.fromLTWH(w * .15, h * .48, w * .4, h * .3);
    for (var step = 0; step <= 5; step++) {
      final y = grilleRect.top + grilleRect.height * step / 5;
      canvas.drawLine(
        Offset(grilleRect.left, y),
        Offset(grilleRect.right, y),
        grille,
      );
    }

    // Green LCD strip.
    final lcd = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * .15, h * .83, w * .7, h * .075),
      Radius.circular(3),
    );
    canvas.drawRRect(lcd, Paint()..color = tokens.lcdSurface);
    canvas.drawRRect(lcd, trim);
    final lcdTick = Paint()
      ..strokeWidth = 1.4
      ..color = tokens.lcdText;
    canvas.drawLine(
      Offset(w * .18, h * .867),
      Offset(w * .52, h * .867),
      lcdTick,
    );
    final marker = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = tokens.brassHighlight;
    canvas.drawLine(
      Offset(w * .38, h * .845),
      Offset(w * .38, h * .89),
      marker,
    );

    // Two tactile knobs.
    for (final cx in [w * .64, w * .8]) {
      final center = Offset(cx, h * .6);
      canvas.drawCircle(center, w * .055, Paint()..color = tokens.control);
      canvas.drawCircle(
        center,
        w * .055,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = tokens.brass,
      );
    }
  }

  @override
  bool shouldRepaint(_RadioHeroIllustration oldDelegate) =>
      oldDelegate.tokens != tokens;
}
