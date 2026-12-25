import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_card_horizon.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_play_button.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_sky.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_voice.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';

/// «استكشف»: the reciters first, then every other section.
class RadioExplorePage extends StatelessWidget {
  const RadioExplorePage({
    required this.host,
    required this.metrics,
    required this.scroll,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final ScrollController scroll;

  /// The sections with a card of their own, and their name on it.
  static const _cards = {
    RadioCategory.qiraat: 'القراءات العشر',
    RadioCategory.quranTranslations: 'ترجمة المعاني',
    RadioCategory.tafsirQuranSciences: 'التفسير',
    RadioCategory.seerahStories: 'السيرة والقصص',
  };

  void _open(RadioCategory category) => host.open(
    RadioPlace.stations,
    shelf: radioCategoryShelf(host.scope, category),
  );

  Future<void> _surprise() async {
    if (await host.scope.discoverRandomStation()) host.returnHome();
  }

  Future<void> _refresh() async {
    final repository = host.scope.repository;
    await repository.refresh(force: true);
    host.say(
      repository.refreshFailure == null
          ? 'الإذاعات محدّثة'
          : 'تعذر تحديث الفهرس. ما زالت القائمة المحفوظة متاحة.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final look = RadioLook.of(context);
    final side = math.max(m.side - 8, 20.0);
    return Stack(
      children: [
        Positioned.fill(
          child: RadioListFade(
            from: m.headerBottom,
            child: ListenableBuilder(
              listenable: host.scope.repository,
              builder: (context, _) {
                final counts = host.scope.repository.categoryCounts;
                int count(RadioCategory category) => counts[category] ?? 0;
                final cards = [
                  for (final card in _cards.entries)
                    if (count(card.key) > 0) card,
                ];
                final rows = [
                  for (final category in RadioCategory.values)
                    if (category != RadioCategory.reciters &&
                        category != RadioCategory.unclassified &&
                        !_cards.containsKey(category) &&
                        count(category) > 0)
                      category,
                ];
                return ListView(
                  controller: scroll,
                  padding: EdgeInsets.fromLTRB(
                    side,
                    m.headerBottom + 22,
                    side,
                    m.listEnd,
                  ),
                  children: [
                    if (count(RadioCategory.reciters) > 0)
                      _Reciters(
                        host: host,
                        metrics: m,
                        width: m.width - side * 2,
                        count: count(RadioCategory.reciters),
                        onOpen: () => _open(RadioCategory.reciters),
                      ),
                    for (var i = 0; i < cards.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Row(
                          children: [
                            for (var j = i; j < i + 2; j++) ...[
                              if (j > i) const SizedBox(width: 14),
                              Expanded(
                                child: j < cards.length
                                    ? _Section(
                                        title: cards[j].value,
                                        tint: RadioTint.of(cards[j].key),
                                        count: count(cards[j].key),
                                        metrics: m,
                                        onTap: () => _open(cards[j].key),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        children: [
                          for (final category in rows)
                            RadioRow(
                              title: category.radioTitle,
                              note: radioCountLabel(count(category)),
                              leading: RadioDisc(RadioTint.of(category)),
                              onTap: () => _open(category),
                            ),
                          RadioRow(
                            title: 'اكتشف إذاعة',
                            leading: const RadioRowIcon(RadioGlyph.shuffle),
                            onTap: () => unawaited(_surprise()),
                          ),
                          RadioRow(
                            title: 'شاشة الراديو',
                            leading: const RadioRowIcon(RadioGlyph.dial),
                            onTap: () => unawaited(
                              Navigator.of(
                                context,
                              ).push(radioLandscapeRoute(scope: host.scope)),
                            ),
                          ),
                          RadioRow(
                            title: 'تحديث الإذاعات',
                            note:
                                host.scope.repository.refreshState ==
                                    RadioCatalogRefreshState.refreshing
                                ? 'جارٍ التحديث'
                                : null,
                            leading: const RadioRowIcon(RadioGlyph.refresh),
                            last: true,
                            onTap: () => unawaited(_refresh()),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        RadioPageHeader(
          metrics: m,
          title: 'استكشف',
          onBack: host.back,
          action: RadioRoundButton(
            label: 'ابحث في الإذاعات',
            onTap: () => host.open(
              RadioPlace.stations,
              shelf: radioEverything(host.scope),
            ),
            child: RadioIcon(RadioGlyph.search, color: look.text),
          ),
        ),
      ],
    );
  }
}

/// The reciters: a living horizon of their own, and a voice to go on with.
class _Reciters extends StatefulWidget {
  const _Reciters({
    required this.host,
    required this.metrics,
    required this.width,
    required this.count,
    required this.onOpen,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final double width;
  final int count;
  final VoidCallback onOpen;

  @override
  State<_Reciters> createState() => _RecitersState();
}

class _RecitersState extends State<_Reciters> {
  static const _famous = [
    'mahmoud-husary',
    'muhammad-minshawi',
    'abdulbasit-abdulsamad',
  ];
  final _cache = RadioSkyCache();
  late final shader = widget.host.createShader();

  /// Chosen once, so it does not change under the finger that starts it.
  late final (RadioStation, bool)? _next = _choose();

  /// The last reciter heard besides the one on air, or a famous one.
  (RadioStation, bool)? _choose() {
    final scope = widget.host.scope;
    final now = scope.selectedStation;
    bool other(RadioStation station) =>
        station.category == RadioCategory.reciters &&
        station.stationId != now?.stationId &&
        (station.reciterCode == null ||
            station.reciterCode != now?.reciterCode);
    final heard = scope.repository.recentStations.where(other).firstOrNull;
    if (heard != null) return (heard, true);
    final all = scope.repository.eligibleStations.where(other);
    final offered =
        _famous
            .map((code) => all.where((s) => s.reciterCode == code).firstOrNull)
            .nonNulls
            .firstOrNull ??
        all.firstOrNull;
    return offered == null ? null : (offered, false);
  }

  void _play(RadioStation station) {
    final scope = widget.host.scope;
    if (scope.selectedStation?.stationId == station.stationId) {
      widget.host.togglePlay();
      return;
    }
    final shelf = radioCategoryShelf(scope, RadioCategory.reciters);
    widget.host.play(station, [
      for (final listing in radioListings(shelf.stations(), byReciter: true))
        ...listing.stations,
    ], shelf.title);
  }

  @override
  void dispose() {
    _cache.dispose();
    shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = widget.metrics;
    final unit = (widget.width / 350).clamp(.8, 1.35);
    final head = 22 + m.scaled(46, height: 1.3) + m.scaled(15);
    final apex = head + 66 * unit;
    final foot = math.max(54.0, m.scaled(16, lines: 1)) + 34;
    final height = apex + foot + 16 * unit;
    // No label of its own: the play button inside must stay reachable.
    return RadioPressable(
      onTap: widget.onOpen,
      sink: .02,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(38),
          boxShadow: look.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(38),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: RadioSkyPainter(
                        sky: RadioSky(apex: apex, stars: .4, spread: .9),
                        dark: look.dark,
                        ground: look.dark ? look.ground : look.card,
                        unit: unit,
                        pixelRatio: MediaQuery.devicePixelRatioOf(context),
                        shader: shader,
                        cache: _cache,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: RadioWavePainter(
                        voice: widget.host.voice,
                        color: look.dark
                            ? const Color(0xFFBFFFE0)
                            : const Color(0xFF0B7A57),
                        dark: look.dark,
                        apex: apex,
                        unit: unit,
                        reach: 74,
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: 26,
                  end: 26,
                  top: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'القراء',
                        style: look.serif(46, color: look.skyText, height: 1.3),
                      ),
                      RadioText(
                        '${radioCountLabel(widget.count)} على مدار الساعة',
                        look.sans(
                          15,
                          color: look.skyText.withValues(alpha: .86),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_next case (final station, final heard))
                  PositionedDirectional(
                    start: 26,
                    end: 18,
                    bottom: 17,
                    height: foot - 34,
                    child: _Continue(
                      host: widget.host,
                      station: station,
                      heard: heard,
                      onPlay: () => _play(station),
                    ),
                  ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(38),
                        border: Border.all(color: look.cardLine),
                      ),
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

class _Continue extends StatelessWidget {
  const _Continue({
    required this.host,
    required this.station,
    required this.heard,
    required this.onPlay,
  });

  final RadioStageHost host;
  final RadioStation station;
  final bool heard;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final name = radioStationDisplayName(station);
    return ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) {
        final on =
            host.scope.selectedStation?.stationId == station.stationId &&
            host.scope.playbackState.hasActivePlaybackIntent;
        return Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  on
                      ? 'تسمع الآن: $name'
                      : heard
                      ? 'تابع: $name'
                      : 'ابدأ مع: $name',
                  style: look.sans(15.5, weight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            RadioPrimaryRound(
              label: on ? 'إيقاف مؤقت' : 'شغّل $name',
              size: 54,
              on: on,
              onTap: onPlay,
            ),
          ],
        );
      },
    );
  }
}

/// A section's card: its own colour rises behind its name.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.tint,
    required this.count,
    required this.metrics,
    required this.onTap,
  });

  final String title;
  final RadioTint tint;
  final int count;
  final RadioMetrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final radius = BorderRadius.circular(30);
    final words =
        metrics.scaled(20, height: 1.4) + metrics.scaled(13, height: 1.4);
    return RadioPressable(
      label: '$title، ${radioCountLabel(count)}',
      onTap: onTap,
      sink: .03,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: look.cardShadow,
        ),
        child: Container(
          height: 66 + words + 22,
          clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: look.cardLine),
          ),
          decoration: BoxDecoration(borderRadius: radius),
          child: CustomPaint(
            painter: RadioCardHorizon(tint: tint, look: look, apex: 52),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 66, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title, maxLines: 1, style: look.serif(20)),
                  ),
                  RadioText(
                    radioCountLabel(count),
                    look.sans(13, color: look.faint),
                    maxLines: 1,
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
